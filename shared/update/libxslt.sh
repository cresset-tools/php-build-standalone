#!/usr/bin/env bash
# libxslt, 1.1.x (its only line). Tags from the GNOME GitLab mirror.
#
# Held at 1.1.43: 1.1.44 raised LIBXML_REQUIRED_VERSION to 2.15.1, and
# libxml2 is held on 2.13.x (see libxml2.sh). Widen this regex in the
# same change that moves libxml2 to 2.15.
. "$(dirname "$0")/../../scripts/update-lib.sh"

tag=$(pbs_latest_git_tag https://gitlab.gnome.org/GNOME/libxslt.git '^v?1\.1\.([0-9]|[1-3][0-9]|4[0-3])$')
ver=$(pbs_strip_v "$tag")
url="https://download.gnome.org/sources/libxslt/1.1/libxslt-$ver.tar.xz"
sha=$(pbs_prefetch_hash "$url")
pbs_emit_update "$ver" "$url" "$sha"
