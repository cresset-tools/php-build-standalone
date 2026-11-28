#!/usr/bin/env bash
# proxy-libintl (Darwin-only gettext stub for glib), 0.x. Pinned to the
# GitHub tag archive.
. "$(dirname "$0")/../../scripts/update-lib.sh"

tag=$(pbs_latest_github_release frida/proxy-libintl '^0\.[0-9]+(\.[0-9]+)?$')
ver="$tag"
url="https://github.com/frida/proxy-libintl/archive/refs/tags/$tag.tar.gz"
sha=$(pbs_prefetch_hash "$url")
pbs_emit_update "$ver" "$url" "$sha"
