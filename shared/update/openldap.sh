#!/usr/bin/env bash
# OpenLDAP, 2.6.x (the LTS line). openldap.org release directory index.
. "$(dirname "$0")/../../scripts/update-lib.sh"

base=https://www.openldap.org/software/download/OpenLDAP/openldap-release
fname=$(pbs_latest_dir_index "$base/" '^openldap-2\.6\.[0-9]+\.tgz$')
ver=$(echo "$fname" | sed -E 's/^openldap-(.*)\.tgz$/\1/')
url="$base/$fname"
sha=$(pbs_prefetch_sha256 "$url")
pbs_emit_update "$ver" "$url" "$sha"
