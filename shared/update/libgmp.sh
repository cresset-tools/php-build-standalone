#!/usr/bin/env bash
# GMP, 6.x, from gmplib.org's download directory.
. "$(dirname "$0")/../../scripts/update-lib.sh"

f=$(pbs_latest_dir_index https://gmplib.org/download/gmp/ '^gmp-6\.[0-9]+\.[0-9]+\.tar\.xz$')
ver=${f#gmp-}; ver=${ver%.tar.xz}
url="https://gmplib.org/download/gmp/$f"
sha=$(pbs_prefetch_hash "$url")
pbs_emit_update "$ver" "$url" "$sha"
