#!/usr/bin/env bash
# libuv, 1.x. Tags from GitHub; tarballs from dist.libuv.org.
. "$(dirname "$0")/../../scripts/update-lib.sh"

tag=$(pbs_latest_github_release libuv/libuv '^v1\.[0-9]+\.[0-9]+$')
ver=$(pbs_strip_v "$tag")
url="https://dist.libuv.org/dist/$tag/libuv-$tag.tar.gz"
sha=$(pbs_prefetch_hash "$url")
pbs_emit_update "$ver" "$url" "$sha"
