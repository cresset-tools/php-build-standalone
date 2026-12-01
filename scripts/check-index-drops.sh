#!/usr/bin/env bash
# Fail when publishing this tree would drop a tag the live index serves.
#
# Usage:
#   check-index-drops.sh <live-tags> <new-tags>...
#
# Both inputs are list-publish-tags.sh output ("<target> <tag>" per line):
#   <live-tags>  what the index serves now:
#                  nix run .#list-publish-tags -- "$PUBLISH_INDEX_BASE"
#   <new-tags>   what this tree would serve — the release-bundle(s) build.yml
#                assembles, i.e. the live build plus every frozen/*.json
#                entry index.nix splices in. Several files are unioned (one
#                per assemble leg).
#
# A tag in <live-tags> but in none of <new-tags> disappears at the next
# publish, and any bougie release or lockfile that pins it breaks — which is
# how the 2026-11-29 rabbitmq 4.2.6 → 4.2.9 bump broke `bougie start` on
# every Mage-OS project. The fix is to freeze the tag, not to drop it:
#   nix run .#freeze-publish-entries -- '<tag-glob>' --reason '...'
#
# Intentional removals go in index-drop-allowlist.json (regex over the tag,
# with a mandatory reason) rather than through any bypass switch, so each
# one is reviewed as a diff.

set -euo pipefail

if [[ $# -lt 2 ]]; then
  echo "usage: $0 <live-tags> <new-tags>..." >&2
  exit 1
fi

live_file="$1"
shift

ALLOWLIST="${INDEX_DROP_ALLOWLIST:-index-drop-allowlist.json}"
if [[ ! -f "$ALLOWLIST" ]]; then
  echo "check-index-drops: $ALLOWLIST not found (run from the php-runtime root)" >&2
  exit 1
fi
if ! jq -e '.entries | type == "array" and all(.[]; (.pattern | type == "string") and (.reason | type == "string") and (.reason | length > 0))' \
    "$ALLOWLIST" >/dev/null; then
  echo "check-index-drops: $ALLOWLIST must be {\"entries\": [{\"pattern\": <regex>, \"reason\": <non-empty>}]}" >&2
  exit 1
fi

if [[ ! -s "$live_file" ]]; then
  # An empty live list would make every check pass; treat it as a fetch
  # failure rather than as "nothing is published".
  echo "check-index-drops: $live_file is empty — refusing to compare against nothing" >&2
  exit 1
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

LC_ALL=C sort -u "$live_file" > "$work/live"
cat "$@" | LC_ALL=C sort -u > "$work/new"
LC_ALL=C comm -23 "$work/live" "$work/new" > "$work/dropped"

# Split the drops into allowlisted and not, recording which entry allowed
# each one so the log says why it was let through.
jq -R -r --slurpfile allow "$ALLOWLIST" '
  split(" ") as [$target, $tag]
  | ([$allow[0].entries[] | select(. as $e | $tag | test($e.pattern))] | first) as $hit
  | if $hit then "ALLOWED\t\($target) \($tag)\t\($hit.reason)"
    else "DROPPED\t\($target) \($tag)" end
' "$work/dropped" > "$work/classified"

allowed="$(grep -c '^ALLOWED' "$work/classified" || true)"
dropped="$(grep -c '^DROPPED' "$work/classified" || true)"

echo "live: $(wc -l < "$work/live") tags; this tree: $(wc -l < "$work/new") tags; missing from this tree: $(wc -l < "$work/dropped") ($allowed allowlisted)"

if [[ "$allowed" -gt 0 ]]; then
  echo
  echo "Allowlisted removals (index-drop-allowlist.json), by reason:"
  grep '^ALLOWED' "$work/classified" | cut -f3 | sort | uniq -c | sed 's/^/  /'
fi

if [[ "$dropped" -eq 0 ]]; then
  echo
  echo "OK: every live tag is still published by this tree."
  exit 0
fi

echo
echo "FAIL: this tree would drop $dropped tag(s) the live index serves:"
grep '^DROPPED' "$work/classified" | cut -f2 | sed 's/^/  /'

# One freeze command per <name>-<version> so the hint is copy-pasteable.
# The tags are no longer built by this tree, so they have to come from the
# index — the live root still serves them as long as this check held.
echo
echo "Freeze them so the next publish keeps serving them:"
grep '^DROPPED' "$work/classified" | cut -f2 | cut -d' ' -f2 \
  | sed -E 's/-(x86_64|aarch64)-.*$//' | LC_ALL=C sort -u \
  | while read -r stem; do
      echo "  nix run .#freeze-publish-entries -- '${stem}-*' --reason 'superseded'"
    done
echo "then commit the frozen/*.json changes. If a removal is intentional, add a"
echo "pattern with a reason to index-drop-allowlist.json instead."
echo "If the missing tags are NEWER than this tree's sources.nix pins, the index"
echo "was published from a later main than this branch: rebase onto main."
exit 1
