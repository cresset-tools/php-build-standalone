#!/usr/bin/env bash
# libavif, 1.x. GitHub tag archive (the release has no separate tarball).
. "$(dirname "$0")/../../scripts/update-lib.sh"

tag=$(pbs_latest_github_release AOMediaCodec/libavif '^v1\.[0-9]+\.[0-9]+$')
ver=$(pbs_strip_v "$tag")
url="https://github.com/AOMediaCodec/libavif/archive/refs/tags/$tag.tar.gz"
sha=$(pbs_prefetch_sha256 "$url")
pbs_emit_update "$ver" "$url" "$sha"
