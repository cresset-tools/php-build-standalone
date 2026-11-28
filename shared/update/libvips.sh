#!/usr/bin/env bash
# libvips, 8.x. The release asset is vips-<ver>.tar.xz (no lib prefix).
. "$(dirname "$0")/../../scripts/update-lib.sh"

tag=$(pbs_latest_github_release libvips/libvips '^v8\.[0-9]+\.[0-9]+$')
ver=$(pbs_strip_v "$tag")
url="https://github.com/libvips/libvips/releases/download/$tag/vips-$ver.tar.xz"
sha=$(pbs_prefetch_hash "$url")
pbs_emit_update "$ver" "$url" "$sha"
