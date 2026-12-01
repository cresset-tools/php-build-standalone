#!/usr/bin/env bash
# libyaml, 0.2.x. Release assets on GitHub are yaml-<ver>.tar.gz.
. "$(dirname "$0")/../../scripts/update-lib.sh"

tag=$(pbs_latest_github_release yaml/libyaml '^v?0\.2\.[0-9]+$')
ver=$(pbs_strip_v "$tag")
url="https://github.com/yaml/libyaml/releases/download/$tag/yaml-$ver.tar.gz"
sha=$(pbs_prefetch_sha256 "$url")
pbs_emit_update "$ver" "$url" "$sha"
