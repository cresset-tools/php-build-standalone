#!/usr/bin/env bash
# OpenJPEG, 2.x. Pinned to the GitHub tag archive.
. "$(dirname "$0")/../../scripts/update-lib.sh"

tag=$(pbs_latest_github_release uclouvain/openjpeg '^v2\.[0-9]+\.[0-9]+$')
ver=$(pbs_strip_v "$tag")
url="https://github.com/uclouvain/openjpeg/archive/refs/tags/$tag.tar.gz"
sha=$(pbs_prefetch_hash "$url")
pbs_emit_update "$ver" "$url" "$sha"
