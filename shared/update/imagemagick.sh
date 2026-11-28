#!/usr/bin/env bash
# ImageMagick, 7.x. Tags are <maj>.<min>.<patch>-<rev>; pinned to the
# GitHub tag archive.
. "$(dirname "$0")/../../scripts/update-lib.sh"

tag=$(pbs_latest_github_release ImageMagick/ImageMagick '^7\.[0-9]+\.[0-9]+-[0-9]+$')
ver="$tag"
url="https://github.com/ImageMagick/ImageMagick/archive/refs/tags/$tag.tar.gz"
sha=$(pbs_prefetch_hash "$url")
pbs_emit_update "$ver" "$url" "$sha"
