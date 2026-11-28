#!/usr/bin/env bash
# Little CMS, 2.x. Release tags are lcms<ver> (lcms2.20 is 2.20).
. "$(dirname "$0")/../../scripts/update-lib.sh"

tag=$(pbs_latest_github_release mm2/Little-CMS '^lcms2\.[0-9]+(\.[0-9]+)?$')
ver="${tag#lcms}"
url="https://github.com/mm2/Little-CMS/releases/download/$tag/lcms2-$ver.tar.gz"
sha=$(pbs_prefetch_hash "$url")
pbs_emit_update "$ver" "$url" "$sha"
