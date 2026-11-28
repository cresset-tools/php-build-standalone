#!/usr/bin/env bash
# libheif, 1.x.
. "$(dirname "$0")/../../scripts/update-lib.sh"

tag=$(pbs_latest_github_release strukturag/libheif '^v1\.[0-9]+\.[0-9]+$')
ver=$(pbs_strip_v "$tag")
url="https://github.com/strukturag/libheif/releases/download/$tag/libheif-$ver.tar.gz"
sha=$(pbs_prefetch_hash "$url")
pbs_emit_update "$ver" "$url" "$sha"
