#!/usr/bin/env bash
# libmemcached (awesomized fork), 1.x. Pinned to the GitHub tag archive.
. "$(dirname "$0")/../../scripts/update-lib.sh"

tag=$(pbs_latest_github_release awesomized/libmemcached '^1\.[0-9]+\.[0-9]+$')
ver="$tag"
url="https://github.com/awesomized/libmemcached/archive/refs/tags/$tag.tar.gz"
sha=$(pbs_prefetch_hash "$url")
pbs_emit_update "$ver" "$url" "$sha"
