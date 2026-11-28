#!/usr/bin/env bash
# GLib, 2.82.x only, the same way libxml2.sh holds 2.13.x: a new GLib minor
# can change its meson options and dependencies (build-glib.sh disables
# most of them by name), so moving minors is a manual review.
. "$(dirname "$0")/../../scripts/update-lib.sh"

tag=$(pbs_latest_git_tag https://gitlab.gnome.org/GNOME/glib.git '^2\.82\.[0-9]+$')
ver="$tag"
url="https://download.gnome.org/sources/glib/2.82/glib-$ver.tar.xz"
sha=$(pbs_prefetch_hash "$url")
pbs_emit_update "$ver" "$url" "$sha"
