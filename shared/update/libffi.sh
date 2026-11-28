#!/usr/bin/env bash
# libffi, 3.x.
. "$(dirname "$0")/../../scripts/update-lib.sh"

tag=$(pbs_latest_github_release libffi/libffi '^v3\.[0-9]+\.[0-9]+$')
ver=$(pbs_strip_v "$tag")
url="https://github.com/libffi/libffi/releases/download/$tag/libffi-$ver.tar.gz"
sha=$(pbs_prefetch_hash "$url")
pbs_emit_update "$ver" "$url" "$sha"
