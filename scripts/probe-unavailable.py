#!/usr/bin/env python3
"""Re-test the PECL extensions listed in sources.extensionUnavailable.

For each PHP minor given (default: the highest phpVersions key, the
newest minor, which is where extensions go missing while upstream catches up; an older
minor's entry is usually a deliberate drop, like protobuf on 8.1), every
extension listed as unavailable is built against that minor at its
current pin. One that now builds is removed from the list in
shared/sources.nix; one that still fails stays. Run from the php-runtime
root.

The probe builds the Linux NTS variant only
(phpVariants.x86_64-linux.<minor>.extensions.<ext>). A successful probe is
a candidate, not a verdict: the edited sources.nix goes into the weekly
PR, whose build.yml run covers zts, musl and Darwin before anyone merges.

It also reports, for PECL-hosted extensions, a newer upstream release
outside the series the pin tracks (apcu 5.2.0 while the pin follows
5.1.x, say). Those need a new series entry by hand, so they are listed,
not applied.

Outputs:
  stdout                  one line per extension
  $GITHUB_STEP_SUMMARY    a markdown table, when set
  $GITHUB_OUTPUT          enabled=<space-separated minor:ext list>
                          summary=<one markdown line per extension>

Usage:
  scripts/probe-unavailable.py [--minor 8.6]... [--system x86_64-linux]
                               [--dry-run]
"""

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
import urllib.request
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from update import version_key  # noqa: E402  (same ordering as update.py)

SOURCES = Path("shared/sources.nix")


def nix_eval_sources() -> dict:
    out = subprocess.run(
        ["nix", "eval", "--json", "--file", str(SOURCES)],
        check=True, capture_output=True, text=True,
    ).stdout
    return json.loads(out)


def pinned_spec(sources: dict, ext: str, minor: str) -> dict | None:
    versions = sources.get(f"{ext}Versions")
    if not versions:
        return None
    row = sources.get("extensionMatrix", {}).get(ext)
    if row:
        series = row.get(minor, row["default"])
    elif len(versions) == 1:
        series = next(iter(versions))
    else:
        return None
    return versions.get(series)


def latest_pecl(ext_url: str) -> str | None:
    """Latest release on PECL for a pecl.php.net/get/<pkg>-<v>.tgz URL."""
    m = re.match(r"https://pecl\.php\.net/get/([A-Za-z0-9_]+)-", ext_url)
    if not m:
        return None
    url = f"https://pecl.php.net/rest/r/{m.group(1).lower()}/allreleases.xml"
    try:
        with urllib.request.urlopen(url, timeout=30) as r:
            xml = r.read().decode()
    except OSError:
        return None
    vs = re.findall(r"<v>([^<]+)</v>", xml)
    return max(vs, key=version_key) if vs else None


def nix_attr_minor(minor: str) -> str:
    return minor.replace(".", "_")


def probe_build(system: str, minor: str, ext: str) -> tuple[bool, str]:
    attr = f".#phpVariants.{system}.{nix_attr_minor(minor)}.extensions.{ext}"
    p = subprocess.run(
        ["nix", "build", "--no-link", attr],
        capture_output=True, text=True,
    )
    if p.returncode == 0:
        return True, ""
    # The first compiler error is the useful line; fall back to the tail.
    lines = p.stderr.splitlines()
    err = next((l for l in lines
                if re.search(r"\.(c|cc|cpp|h):\d+:\d+: (fatal )?error:", l)), None)
    err = err or next((l for l in lines if re.search(r"error:|Error \d", l)
                       and "Cannot build" not in l), None)
    err = (err or (lines[-1] if lines else "build failed")).strip()
    return False, re.sub(r"^>\s*(/build/sources/)?", "", err)[:200]


def remove_from_list(text: str, minor: str, ext: str) -> str:
    """Drop `"ext"` from extensionUnavailable."<minor>" in sources.nix text.

    If the name sits alone on its line, the line goes too, along with the
    comment run directly above it when that run starts with `# <ext>:`
    (the per-entry reason, as lzf has).
    """
    start = text.index("  extensionUnavailable = {")
    end = text.index("\n  };\n", start)
    block = text[start:end]
    m = re.search(rf'^    "{re.escape(minor)}" = \[(.*?)\];', block, re.S | re.M)
    if not m:
        raise SystemExit(f'extensionUnavailable."{minor}" not found')
    quoted = f'"{ext}"'
    out: list[str] = []
    for line in m.group(1).split("\n"):
        if line.strip() == quoted:
            k = len(out)
            while k > 0 and out[k - 1].strip().startswith("#"):
                k -= 1
            if k < len(out) and out[k].strip().startswith(f"# {ext}:"):
                del out[k:]
            continue
        if quoted in line:
            line = re.sub(rf'{re.escape(quoted)} ?', "", line).rstrip()
            if not line.strip():
                continue
        out.append(line)
    new_block = block[:m.start(1)] + "\n".join(out) + block[m.end(1):]
    return text[:start] + new_block + text[end:]


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--minor", action="append", default=[],
                    help="PHP minor to probe (repeatable). Default: the highest phpVersions key.")
    ap.add_argument("--system", default="x86_64-linux")
    ap.add_argument("--dry-run", action="store_true",
                    help="Build and report, but leave sources.nix alone.")
    args = ap.parse_args()

    sources = nix_eval_sources()
    unavailable: dict[str, list[str]] = sources.get("extensionUnavailable", {})
    # Not sources.latestPhp: that is the newest *stable* minor (the default
    # flake output), while extensions go missing on the newest one.
    minors = args.minor or [max(sources["phpVersions"], key=version_key)]

    text = SOURCES.read_text()
    enabled: list[str] = []
    rows: list[tuple[str, str, str, str, str]] = []

    for minor in minors:
        names = unavailable.get(minor, [])
        # One extension off the list at a time. The per-ext tarball depends
        # on the minor's whole tree (closures, store-path manifests), so
        # with several taken off at once a single broken one fails every
        # probe and the errors land on the wrong names.
        try:
            for ext in names:
                SOURCES.write_text(remove_from_list(text, minor, ext))
                spec = pinned_spec(sources, ext, minor)
                pin = spec["version"] if spec else "?"
                newer = ""
                if spec:
                    latest = latest_pecl(spec["url"])
                    if latest and version_key(latest) > version_key(pin):
                        newer = latest
                ok, err = probe_build(args.system, minor, ext)
                status = "builds" if ok else "fails"
                print(f"{minor} {ext} {pin}: {status}"
                      + (f" — {err}" if err else "")
                      + (f" (newer upstream: {newer})" if newer else ""),
                      flush=True)
                note = "; ".join(x for x in (err, f"newer upstream: {newer}" if newer else "") if x)
                rows.append((minor, ext, pin, status, note))
                if ok:
                    enabled.append(f"{minor}:{ext}")
        finally:
            SOURCES.write_text(text)

    if not args.dry_run:
        for item in enabled:
            minor, ext = item.split(":", 1)
            text = remove_from_list(text, minor, ext)
        SOURCES.write_text(text)

    summary_lines = [
        f"- PHP {m}: `{e}` {p} **{s}**" + (f" — {n}" if n else "")
        for m, e, p, s, n in rows
    ]
    if (path := os.environ.get("GITHUB_STEP_SUMMARY")):
        with open(path, "a") as f:
            f.write("## Unavailable-extension probe\n\n")
            f.write("| PHP | extension | pin | result | note |\n|---|---|---|---|---|\n")
            for m, e, p, s, n in rows:
                f.write(f"| {m} | {e} | {p} | {s} | {n.replace('|', '/')} |\n")
    if (path := os.environ.get("GITHUB_OUTPUT")):
        with open(path, "a") as f:
            f.write(f"enabled={' '.join(enabled)}\n")
            f.write("summary<<EOF\n" + "\n".join(summary_lines) + "\nEOF\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
