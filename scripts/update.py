#!/usr/bin/env python3
# Per-package update orchestrator. Walks shared/update/ for *.sh
# scripts, runs them with the current (version, url, hash) in env,
# parses their JSON output, and rewrites shared/sources.nix.
#
# Per-script discovery: filename is the attr path. Top-level scripts
# (shared/update/zlib.sh) update sources.<name>; nested directories
# (shared/update/phpVersions/8.5.sh) update sources.<dir>."<key>", at any
# depth (shared/update/opensearchVersions/2/plugins/analysis-icu.sh is
# sources.opensearchVersions."2".plugins.analysis-icu).
#
# Per-script contract:
#   env IN:  PBS_PNAME           — leaf name (e.g. "zlib", "8.5")
#            PBS_ATTR_PATH       — dotted path ("zlib", "phpVersions.8.5")
#            PBS_OLD_VERSION     — current version
#            PBS_OLD_URL         — current url
#            PBS_OLD_SHA256      — current sha256 (or sha512, see below)
#            PBS_HASH_ALGO       — "sha256", or "sha512" for a pin that
#                                  carries sha512 instead (rabbitmq,
#                                  opensearch); pbs_prefetch_hash honours it
#   stdout:  single-line JSON {"version", "url", "<PBS_HASH_ALGO>"} on
#            success
#            or {} for "no update available" / no-op
#   exit:    0 on success (including no-op); non-zero is a hard failure
#
# Rewriting: the orchestrator is the SOLE writer of sources.nix. Scripts
# only emit data. This keeps the file format under one set of rules and
# means scripts don't need to know anything about Nix syntax. Worker
# scripts run in parallel; sources.nix mutation is single-threaded.
#
# Usage:
#   scripts/update.py                       # all packages
#   scripts/update.py --package zlib        # one package, by leaf name
#   scripts/update.py --package phpVersions.8.5
#   scripts/update.py --commit              # one git commit per package
#   scripts/update.py --dry-run             # show what would change

from __future__ import annotations

import argparse
import concurrent.futures
import json
import os
import re
import subprocess
import sys
import threading
from dataclasses import dataclass
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
SOURCES_NIX = REPO / "shared" / "sources.nix"
UPDATE_DIR = REPO / "shared" / "update"


@dataclass
class UpdateTarget:
    script: Path           # absolute path to update.sh
    attr_path: list[str]   # e.g. ["zlib"] or ["phpVersions", "8.5"]
    pname: str             # leaf attr name

    @property
    def dotted(self) -> str:
        return ".".join(self.attr_path)


def discover_targets() -> list[UpdateTarget]:
    targets: list[UpdateTarget] = []
    for script in sorted(UPDATE_DIR.rglob("*.sh")):
        rel = script.relative_to(UPDATE_DIR)
        parts = list(rel.parts)
        parts[-1] = parts[-1].removesuffix(".sh")
        targets.append(UpdateTarget(
            script=script,
            attr_path=parts,
            pname=parts[-1],
        ))
    return targets


def read_sources() -> dict:
    out = subprocess.run(
        ["nix", "eval", "--json", "--file", str(SOURCES_NIX)],
        check=True, capture_output=True, text=True,
    ).stdout
    return json.loads(out)


def hash_algo(pin: dict) -> str:
    """The hash field a pin carries. Most are sha256; a few copy the sha512
    upstream publishes. The script must emit the same one, because
    rewrite_field only replaces fields and never adds or removes them."""
    return "sha512" if "sha512" in pin else "sha256"


def lookup(data: dict, attr_path: list[str]) -> dict:
    cur = data
    for k in attr_path:
        cur = cur[k]
    return cur


def run_script(t: UpdateTarget, current: dict) -> dict | None:
    """Run one update script. Returns parsed JSON dict, or None if noop."""
    env = os.environ.copy()
    env["PBS_PNAME"] = t.pname
    env["PBS_ATTR_PATH"] = t.dotted
    env["PBS_OLD_VERSION"] = current.get("version", "")
    env["PBS_OLD_URL"] = current.get("url", "")
    algo = hash_algo(current)
    env["PBS_HASH_ALGO"] = algo
    env["PBS_OLD_SHA256"] = current.get(algo, "")

    proc = subprocess.run(
        ["bash", str(t.script)],
        env=env, capture_output=True, text=True,
    )
    if proc.returncode != 0:
        raise RuntimeError(
            f"{t.dotted}: script failed (exit {proc.returncode})\n"
            f"--- stderr ---\n{proc.stderr}\n--- stdout ---\n{proc.stdout}"
        )

    out = proc.stdout.strip()
    if not out:
        return None
    try:
        result = json.loads(out)
    except json.JSONDecodeError as e:
        raise RuntimeError(
            f"{t.dotted}: script output is not valid JSON: {e}\n"
            f"stdout: {out!r}"
        )
    if not result:
        return None  # explicit {} = no-op
    for k in ("version", "url", algo):
        if k not in result:
            raise RuntimeError(f"{t.dotted}: script output missing key '{k}': {result}")
    # A failed prefetch inlined as `"$(pbs_prefetch_hash ...)"` reaches here
    # as an empty string (set -e does not fire on it), so check the shape.
    want = {"sha256": 64, "sha512": 128}[algo]
    if not re.fullmatch(rf"[0-9a-f]{{{want}}}", result[algo]):
        raise RuntimeError(
            f"{t.dotted}: {algo} {result[algo]!r} is not {want} hex digits "
            f"(did the download fail?)")
    return result


# ----- version ordering ----------------------------------------------------
#
# Only used to answer one question: is the version an update script just
# offered OLDER than the one already pinned? Upstream metadata flaps, and a
# regressed pin is worse than a missed bump — see is_regression().

# dev < alpha < beta < rc < final. Longer spellings first in the pattern so
# "alpha"/"beta" win over the bare "a"/"b" forms.
_PRE_RANK = {"dev": 0, "alpha": 1, "a": 1, "beta": 2, "b": 2, "pre": 3, "rc": 3}
_FINAL_RANK = (99, 0)

_VER_RE = re.compile(
    r"^(?P<rel>\d+(?:[._-]\d+)*)"
    r"(?:[._-]?(?P<pre>dev|alpha|beta|pre|rc|a|b)\.?(?P<pren>\d*))?"
    r"(?P<rest>.*)$",
    re.IGNORECASE,
)


def _natural(s: str) -> tuple:
    """Digit runs compared numerically, so "+10" sorts above "+9"."""
    return tuple(
        (1, int(run)) if run.isdigit() else (0, run)
        for run in re.findall(r"\d+|\D+", s)
    )


def version_key(v: str) -> tuple:
    """Sort key for a pinned version string.

    Shaped (release, prerelease, remainder) so that:
      * numeric components compare numerically — 3.10 > 3.9, 1.12 > 1.11.4
      * a prerelease sorts BELOW the matching final — 3.2.17RC1 < 3.2.17,
        which matters because igbinary is pinned at an RC and promoting it
        to the final release must not look like a downgrade
      * trailing build metadata still orders naturally — 21.0.11+10 >
        21.0.11+9 (jdk)

    Returns an empty release tuple for anything that doesn't start with a
    number; is_regression() declines to judge those rather than guess.
    """
    m = _VER_RE.match(v.strip())
    if not m:
        return ((), _FINAL_RANK, _natural(v))
    rel = tuple(int(x) for x in re.split(r"[._-]", m["rel"]))
    if m["pre"]:
        pre = (_PRE_RANK[m["pre"].lower()], int(m["pren"] or 0))
    else:
        pre = _FINAL_RANK
    return (rel, pre, _natural(m["rest"] or ""))


def is_regression(old: str, new: str) -> bool:
    """True when `new` is strictly older than `old`.

    Guards against upstream metadata flapping. php.net's release endpoint
    briefly reported 8.2.33 while 8.2.34 was the pinned current release;
    the resulting bump regressed the pin and collided with the already
    frozen 8.2.33 artifact ("tag ... appears in both a live build and
    frozen file"), taking out assemble + the reproducibility audit on
    PR #120 while every build leg stayed green.

    Declines to judge when either side has no leading numeric release, so
    an unrecognised scheme is left to behave as it did before rather than
    being refused on a guess.
    """
    if not old or not new:
        return False
    ko, kn = version_key(old), version_key(new)
    if not ko[0] or not kn[0]:
        return False
    return kn < ko


def is_prerelease(v: str) -> bool:
    """True when `v` carries a prerelease marker (rc/beta/alpha/dev/pre).

    PBS ships release builds, so the orchestrator declines to bump a pin
    onto a prerelease. Most update scripts already can't offer one —
    pbs_latest_github_release filters draft/prerelease via the API — so
    this firing means a script's filter missed something and is worth a
    look rather than a silent skip.

    Note this governs what the updater may *write*. sources.nix carries
    deliberate prerelease pins (igbinary 3.2.17RC1, the first release that
    builds against PHP 8.5, which PECL itself labels stable; xdebug
    3.6.0alpha1 for PHP 8.6). Their scripts may offer a later prerelease
    while the pin is on one, and only this stable -> prerelease direction
    is refused.
    """
    if not v:
        return False
    m = _VER_RE.match(v.strip())
    return bool(m and m["pre"])


# (old, new, expect_regression) — exercised by --self-check.
_VERSION_CASES = [
    ("8.2.34", "8.2.33", True),    # the php.net flap this guard exists for
    ("8.2.34", "8.2.35", False),
    ("8.2.34", "8.2.34", False),
    ("3.9", "3.10", False),        # numeric, not lexicographic
    ("3.10", "3.9", True),
    ("3.130", "3.131", False),     # nss
    ("1.11.4", "1.12", False),     # libzip dropped a component
    ("1.12", "1.11.4", True),
    ("3.53.4", "3.54.0", False),   # sqlite
    ("27.3.4.11", "27.3.4.12", False),
    ("8.5.9", "8.5.10", False),    # the bump that started all this
    ("20260512-3.1", "20261001-3.1", False),   # libedit's date scheme
    ("20261001-3.1", "20260512-3.1", True),
    ("7.1.2-21", "7.1.2-22", False),           # imagemagick
    ("7.1.2-22", "7.1.2-21", True),
    ("7.1.2-21", "7.1.3", False),
    ("21.0.11+10", "21.0.12+1", False),        # jdk build metadata
    ("21.0.11+9", "21.0.11+10", False),
    ("21.0.11+10", "21.0.11+9", True),
    ("3.2.17RC1", "3.2.17", False),            # igbinary: RC -> final
    ("3.2.17", "3.2.17RC1", True),
    ("3.2.17RC1", "3.2.17RC2", False),
    ("3.2.17RC2", "3.2.17RC1", True),
    ("1.0.0beta2", "1.0.0", False),
    ("1.0.0", "1.0.0beta2", True),
    ("1.0.0alpha1", "1.0.0beta1", False),
    ("", "1.2.3", False),          # missing side: decline to judge
    ("1.2.3", "", False),
    ("weird", "1.2.3", False),     # unparseable: decline to judge
    ("1.2.3", "weird", False),
]


# (version, expect_prerelease) — exercised by --self-check.
_PRERELEASE_CASES = [
    ("3.2.17RC1", True),
    ("3.2.17rc1", True),
    ("3.2.17", False),
    ("1.0.0beta2", True),
    ("1.0.0alpha1", True),
    ("1.0.0dev", True),
    ("8.2.34", False),
    ("1.11.4", False),
    ("20260512-3.1", False),   # a date, not a prerelease
    ("7.1.2-21", False),       # trailing patch component
    ("21.0.11+10", False),     # build metadata
    ("18.6", False),
    ("", False),
]


def pin_paths(data, path=()):
    """Every pinned source in sources.nix: an attrset with url + version
    (which may itself hold nested pins, as opensearchVersions does)."""
    if isinstance(data, dict):
        if "url" in data and "version" in data:
            yield list(path)
        for k, v in data.items():
            yield from pin_paths(v, (*path, k))


def check_coverage() -> int:
    """Every pin has an update script and every script has a pin. A pin
    with no script silently never moves; a script with no pin fails the
    weekly run."""
    # Keyed on the dotted path, which is what both sides agree on; the
    # file path is kept for the message, because a key may itself contain
    # dots (amqpVersions."2.2" is amqpVersions/2.2.sh, not 2/2.sh).
    pins = {".".join(p): "/".join(p) for p in pin_paths(read_sources())}
    scripts = {t.dotted for t in discover_targets()}
    for p in sorted(pins.keys() - scripts):
        print(f"FAIL {p}: pinned in sources.nix with no "
              f"shared/update/{pins[p]}.sh", file=sys.stderr)
    for s in sorted(scripts - pins.keys()):
        print(f"FAIL {s}: update script with no pin in sources.nix",
              file=sys.stderr)
    return len(pins.keys() ^ scripts)


def self_check() -> int:
    bad = 0
    for old, new, want in _VERSION_CASES:
        got = is_regression(old, new)
        if got != want:
            print(f"FAIL is_regression({old!r}, {new!r}) = {got}, want {want}",
                  file=sys.stderr)
            bad += 1
    for v, want in _PRERELEASE_CASES:
        got = is_prerelease(v)
        if got != want:
            print(f"FAIL is_prerelease({v!r}) = {got}, want {want}",
                  file=sys.stderr)
            bad += 1
    total = len(_VERSION_CASES) + len(_PRERELEASE_CASES)
    if bad:
        print(f"{bad}/{total} version cases failed", file=sys.stderr)
        return 1
    print(f"version ordering + prerelease detection: {total} cases OK")
    if check_coverage():
        return 1
    print(f"update-script coverage: {len(discover_targets())} pins, all scripted")
    return 0


# ----- sources.nix rewriting -----------------------------------------------

def find_block(text: str, attr_path: list[str]) -> tuple[int, int]:
    r"""Find (start, end) char indices of the inner body of an attrset
    block matching attr_path. The body is the text *between* the outer
    `{` and `}` (exclusive of both). Brace-counted, so nested blocks
    (e.g. phpVersions.{ "8.5" = { ... }; }) work.

    Each level is searched for inside its parent's body, at the indent
    sources.nix uses for that depth: two spaces per level, so
    /^  NAME = \{/ at the top, /^    "?KEY"? = \{/ one level down, and so
    on. Keys may be quoted ("8.5") or bare.
    """
    start, end = 0, len(text)
    for depth, key in enumerate(attr_path, start=1):
        body = text[start:end]
        indent = "  " * depth
        if depth == 1:
            head = re.compile(r'^' + indent + re.escape(key) + r' = \{', re.MULTILINE)
        else:
            head = re.compile(r'^' + indent + r'"?' + re.escape(key) + r'"? = \{', re.MULTILINE)
        m = head.search(body)
        if not m:
            raise KeyError(f"attr {'.'.join(attr_path[:depth])} not found in sources.nix")
        b_start, b_end = _scan_braces(body, m.end())
        start, end = start + b_start, start + b_end
    return start, end


def _scan_braces(text: str, after_open: int) -> tuple[int, int]:
    """Given an index just after a `{`, return (after_open, index_of_matching_close)."""
    depth = 1
    i = after_open
    while i < len(text):
        c = text[i]
        if c == '{':
            depth += 1
        elif c == '}':
            depth -= 1
            if depth == 0:
                return after_open, i
        i += 1
    raise ValueError("unbalanced braces while scanning sources.nix block")


def rewrite_field(block_text: str, field: str, value: str, indent: str) -> str:
    """Replace a single `  field = "...";` line within an attrset body.
    The field must already exist; we don't insert new fields.

    Only a line at the block's own field indent matches, so a nested
    attrset's fields are left alone: opensearchVersions."2" holds its
    plugins' url/sha512/version one level further in."""
    pat = re.compile(
        r'(^' + indent + re.escape(field) + r' = ")[^"]*(")',
        re.MULTILINE,
    )
    new, n = pat.subn(lambda m: m.group(1) + value + m.group(2), block_text, count=1)
    if n == 0:
        raise KeyError(f"field '{field}' not found in block")
    return new


def apply_update(text: str, attr_path: list[str], fields: dict) -> str:
    start, end = find_block(text, attr_path)
    body = text[start:end]
    indent = "  " * (len(attr_path) + 1)
    for k, v in fields.items():
        body = rewrite_field(body, k, v, indent)
    return text[:start] + body + text[end:]


# ----- driver --------------------------------------------------------------

def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--package", "-p", action="append", default=[],
                    help="Update only this package (repeatable). Match by "
                         "leaf name (zlib) or dotted path (phpVersions.8.5).")
    ap.add_argument("--dry-run", "-n", action="store_true",
                    help="Print proposed changes; don't touch sources.nix.")
    ap.add_argument("--commit", action="store_true",
                    help="git-commit each package's bump separately.")
    ap.add_argument("--workers", "-j", type=int, default=4,
                    help="Parallel script workers (default 4).")
    ap.add_argument("--self-check", action="store_true",
                    help="Verify the version-ordering guard and that every "
                         "pin has an update script, then exit. Runs no update "
                         "scripts and touches no files.")
    args = ap.parse_args()

    if args.self_check:
        return self_check()

    targets = discover_targets()
    if args.package:
        wanted = set(args.package)
        targets = [t for t in targets if t.pname in wanted or t.dotted in wanted]
        if not targets:
            print(f"no update scripts match: {args.package}", file=sys.stderr)
            return 2

    sources = read_sources()

    # Run all scripts in parallel; collect (target, result) pairs.
    results: list[tuple[UpdateTarget, dict | None, Exception | None]] = []
    log_lock = threading.Lock()

    def worker(t: UpdateTarget):
        try:
            cur = lookup(sources, t.attr_path)
        except KeyError:
            return (t, None, RuntimeError(
                f"{t.dotted}: no entry in sources.nix; "
                f"the script exists but the attr does not"))
        with log_lock:
            print(f"  {t.dotted}: checking (current {cur.get('version','?')})", file=sys.stderr)
        try:
            return (t, run_script(t, cur), None)
        except Exception as e:
            return (t, None, e)

    with concurrent.futures.ThreadPoolExecutor(max_workers=args.workers) as ex:
        for r in ex.map(worker, targets):
            results.append(r)

    # Apply rewrites sequentially. Single-writer: avoids interleaved
    # text edits stomping each other.
    text = SOURCES_NIX.read_text()
    any_changes = False
    failures = 0
    refused: list[tuple[str, str, str, str]] = []

    for t, new, err in results:
        if err is not None:
            print(f"FAIL {t.dotted}: {err}", file=sys.stderr)
            failures += 1
            continue
        cur = lookup(sources, t.attr_path)
        if new is None:
            print(f"  {t.dotted}: no-op")
            continue
        # Skip if nothing actually changed.
        algo = hash_algo(cur)
        if all(new.get(k) == cur.get(k) for k in ("version", "url", algo)):
            print(f"  {t.dotted}: already {new['version']}")
            continue

        old_v = cur.get("version", "?")
        new_v = new["version"]

        # Never walk a pin backwards. Upstream metadata flaps, and a
        # regressed pin is worse than a missed bump: a version we have
        # already shipped is frozen as superseded, so re-pinning it makes
        # the index builder refuse the whole tree. Refuse just this entry
        # and let every other bump through — the weekly run opens one PR
        # for all packages, and failing here would discard the good ones.
        why = None
        if is_regression(old_v, new_v):
            why = "upstream older than pinned"
        elif is_prerelease(new_v) and not is_prerelease(old_v):
            why = "upstream offered a prerelease"
        if why:
            print(f"  {t.dotted}: REFUSED {old_v} -> {new_v} "
                  f"({why}; pin left alone)", flush=True)
            if os.environ.get("GITHUB_ACTIONS"):
                print(
                    f"::error file=shared/sources.nix::{t.dotted}: refused "
                    f"{old_v} -> {new_v} ({why}); pin left at {old_v}",
                )
            refused.append((t.dotted, old_v, new_v, why))
            continue

        print(f"  {t.dotted}: {old_v} -> {new_v}")

        text = apply_update(text, t.attr_path, {
            "url": new["url"],
            algo: new[algo],
            "version": new_v,
        })
        any_changes = True

        if args.commit and not args.dry_run:
            SOURCES_NIX.write_text(text)
            subprocess.run(
                ["git", "-C", str(REPO), "add", str(SOURCES_NIX.relative_to(REPO))],
                check=True,
            )
            subprocess.run(
                ["git", "-C", str(REPO), "commit", "-m",
                 f"sources: {t.dotted} {old_v} -> {new_v}"],
                check=True,
            )

    if any_changes and not args.commit and not args.dry_run:
        SOURCES_NIX.write_text(text)
        print(f"updated {SOURCES_NIX.relative_to(REPO)}")
    elif args.dry_run and any_changes:
        print("(dry-run; no files written)")

    if refused:
        sys.stdout.flush()
        print(f"\n{len(refused)} pin(s) left untouched:", file=sys.stderr)
        for dotted, old_v, new_v, why in refused:
            print(f"  {dotted}: {old_v} -> {new_v} refused ({why})",
                  file=sys.stderr)
        print("If one of these is a deliberate change rather than an upstream "
              "flap, edit shared/sources.nix by hand.", file=sys.stderr)

    # A refusal must not abort this process: update-sources.yml invokes it
    # under `set -e`, so exiting non-zero here would skip
    # create-pull-request and throw away every other package's bump over
    # one bad entry. Instead we report the count as a step output and let
    # the workflow fail a later step, once the good bumps are safely in
    # the PR. See "Fail on refused pins" in update-sources.yml.
    gh_output = os.environ.get("GITHUB_OUTPUT")
    if gh_output:
        with open(gh_output, "a", encoding="utf-8") as fh:
            fh.write(f"refused={len(refused)}\n")

    gh_summary = os.environ.get("GITHUB_STEP_SUMMARY")
    if gh_summary and refused:
        with open(gh_summary, "a", encoding="utf-8") as fh:
            fh.write("### Refused pin updates\n\n")
            fh.write("| package | pinned | offered | reason |\n")
            fh.write("| --- | --- | --- | --- |\n")
            for dotted, old_v, new_v, why in refused:
                fh.write(f"| `{dotted}` | `{old_v}` | `{new_v}` | {why} |\n")
            fh.write("\nThe pins above were left alone; every other bump in "
                     "this run still landed in the PR.\n")

    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
