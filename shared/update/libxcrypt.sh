#!/usr/bin/env bash
# libxcrypt, 4.x.
. "$(dirname "$0")/../../scripts/update-lib.sh"

tag=$(pbs_latest_github_release besser82/libxcrypt '^v4\.[0-9]+\.[0-9]+$')
ver=$(pbs_strip_v "$tag")
url="https://github.com/besser82/libxcrypt/releases/download/$tag/libxcrypt-$ver.tar.xz"
sha=$(pbs_prefetch_hash "$url")
pbs_emit_update "$ver" "$url" "$sha"
