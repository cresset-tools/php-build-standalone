#!/usr/bin/env bash
# Print every artifact an index publishes, one "<target> <tag>" line each,
# sorted and de-duplicated.
#
# Usage:
#   list-publish-tags.sh [--index-version <V>] <index-tree-dir | index-base-url>...
#
# Each argument is either a local publish tree (the output of
# `nix build .#release-bundle`, or merge-publish-tree's merged/) or the base
# URL of a served index (https://index.bougie.tools). Both are read the same
# way the client reads them: index.json names the snapshot version and each
# target's sections; every section lists its artifacts. Several arguments are
# unioned — pass the linux, musl and darwin bundles together to get what the
# merged publish would serve.
#
# --index-version <V> reads sections from the /versions/<V>/ snapshot instead
# of the one the root points at (for a URL source; older snapshots stay
# served), skipping sections that snapshot lacks. Use it to ask what an
# earlier publish served.
#
# Consumed by check-index-drops.sh in CI (build.yml `index-drop-check`).

set -euo pipefail

INDEX_VERSION=""
SOURCES=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --index-version)
      INDEX_VERSION="$2"
      shift 2
      ;;
    -*)
      echo "unknown option: $1" >&2
      exit 1
      ;;
    *)
      SOURCES+=("$1")
      shift
      ;;
  esac
done

if [[ ${#SOURCES[@]} -eq 0 ]]; then
  echo "usage: $0 [--index-version <V>] <index-tree-dir | index-base-url>..." >&2
  exit 1
fi

read_from() { # <source> <absolute path under the index root>
  local src="$1" path="$2"
  if [[ -d "$src" ]]; then
    cat "$src$path"
  else
    curl -fsSL --retry 3 "${src%/}$path"
  fi
}

list_one() {
  local src="$1"
  local root version
  root="$(read_from "$src" /index.json)"
  version="$(echo "$root" | jq -r '.version')"
  if [[ -z "$version" || "$version" == "null" ]]; then
    echo "list-publish-tags: $src/index.json has no .version" >&2
    exit 1
  fi
  [[ -n "$INDEX_VERSION" ]] && version="$INDEX_VERSION"

  local target section body
  while IFS=$'\t' read -r target section; do
    if [[ -n "$INDEX_VERSION" ]]; then
      body="$(read_from "$src" "/versions/$version/targets/$target/sections/$section.json" 2>/dev/null)" || continue
    else
      body="$(read_from "$src" "/versions/$version/targets/$target/sections/$section.json")"
    fi
    echo "$body" | jq -r --arg t "$target" '.artifacts[] | "\($t) \(.tag)"'
  done < <(echo "$root" | jq -r '.targets | to_entries[] | .key as $t | .value.sections | keys[] | "\($t)\t\(.)"')
}

for src in "${SOURCES[@]}"; do
  list_one "$src"
done | LC_ALL=C sort -u
