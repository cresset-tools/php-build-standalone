#!/usr/bin/env bash
# libde265 (HEVC decoder for libheif), 1.x.
. "$(dirname "$0")/../../scripts/update-lib.sh"

tag=$(pbs_latest_github_release strukturag/libde265 '^v1\.[0-9]+\.[0-9]+$')
ver=$(pbs_strip_v "$tag")
url="https://github.com/strukturag/libde265/releases/download/$tag/libde265-$ver.tar.gz"
sha=$(pbs_prefetch_hash "$url")
pbs_emit_update "$ver" "$url" "$sha"
