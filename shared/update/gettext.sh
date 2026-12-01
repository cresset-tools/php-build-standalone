#!/usr/bin/env bash
# GNU gettext (Darwin libintl). ftp.gnu.org directory index.
. "$(dirname "$0")/../../scripts/update-lib.sh"

fname=$(pbs_latest_dir_index https://ftp.gnu.org/gnu/gettext/ '^gettext-[0-9]+(\.[0-9]+)+\.tar\.xz$')
ver=$(echo "$fname" | sed -E 's/^gettext-(.*)\.tar\.xz$/\1/')
url="https://ftp.gnu.org/gnu/gettext/$fname"
sha=$(pbs_prefetch_sha256 "$url")
pbs_emit_update "$ver" "$url" "$sha"
