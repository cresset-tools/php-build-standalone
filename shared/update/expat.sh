#!/usr/bin/env bash
# expat, 2.x. Release tags are R_<maj>_<min>_<patch>.
. "$(dirname "$0")/../../scripts/update-lib.sh"

tag=$(pbs_latest_github_release libexpat/libexpat '^R_2_[0-9]+_[0-9]+$')
ver=$(echo "${tag#R_}" | tr _ .)
url="https://github.com/libexpat/libexpat/releases/download/$tag/expat-$ver.tar.xz"
sha=$(pbs_prefetch_hash "$url")
pbs_emit_update "$ver" "$url" "$sha"
