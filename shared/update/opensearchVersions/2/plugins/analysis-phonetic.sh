#!/usr/bin/env bash
# OpenSearch 2.x analysis-phonetic plugin. A plugin only loads into the exact core
# version it was built for, so this resolves the core version the way
# ../../2.sh does instead of tracking the plugin on its own.
. "$(dirname "$0")/../../../../../scripts/update-lib.sh"

ver=$(pbs_latest_github_release opensearch-project/OpenSearch '^2\.[0-9]+\.[0-9]+$')
url="https://artifacts.opensearch.org/releases/plugins/analysis-phonetic/$ver/analysis-phonetic-$ver.zip"
sha=$(pbs_prefetch_hash "$url")
pbs_emit_update "$ver" "$url" "$sha"
