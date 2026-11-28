#!/usr/bin/env bash
# libxslt, 1.1.x (its only line). Tags from the GNOME GitLab mirror.
. "$(dirname "$0")/../../scripts/update-lib.sh"

tag=$(pbs_latest_git_tag https://gitlab.gnome.org/GNOME/libxslt.git '^v?1\.1\.[0-9]+$')
ver=$(pbs_strip_v "$tag")
url="https://download.gnome.org/sources/libxslt/1.1/libxslt-$ver.tar.xz"
sha=$(pbs_prefetch_hash "$url")
pbs_emit_update "$ver" "$url" "$sha"
