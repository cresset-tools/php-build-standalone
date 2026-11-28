#!/usr/bin/env bash
# libevent, 2.1.x-stable only: upstream's 2.2 line is still tagged -alpha.
# The pinned version drops the -stable suffix (see sources.nix); the URL
# keeps it.
. "$(dirname "$0")/../../scripts/update-lib.sh"

tag=$(pbs_latest_github_release libevent/libevent '^release-2\.1\.[0-9]+-stable$')
ver=${tag#release-}; ver=${ver%-stable}
url="https://github.com/libevent/libevent/releases/download/$tag/libevent-$ver-stable.tar.gz"
sha=$(pbs_prefetch_hash "$url")
pbs_emit_update "$ver" "$url" "$sha"
