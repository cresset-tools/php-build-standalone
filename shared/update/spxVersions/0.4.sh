#!/usr/bin/env bash
# SPX, 0.4.x line. Not on PECL; pinned to the GitHub tag archive.
. "$(dirname "$0")/../../../scripts/update-lib.sh"

tag=$(pbs_latest_github_release NoiseByNorthwest/php-spx '^v0\.4\.[0-9]+$')
ver=$(pbs_strip_v "$tag")
url="https://github.com/NoiseByNorthwest/php-spx/archive/refs/tags/$tag.tar.gz"
sha=$(pbs_prefetch_hash "$url")
pbs_emit_update "$ver" "$url" "$sha"
