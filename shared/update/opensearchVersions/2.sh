#!/usr/bin/env bash
# OpenSearch 2.x (the -min distribution, no bundled JDK). The pin carries
# sha512 (PBS_HASH_ALGO). Its plugins have their own scripts under
# opensearchVersions/2/plugins/, which resolve the same version the same way
# so the weekly bump moves core and plugins together.
. "$(dirname "$0")/../../../scripts/update-lib.sh"

ver=$(pbs_latest_github_release opensearch-project/OpenSearch '^2\.[0-9]+\.[0-9]+$')
url="https://artifacts.opensearch.org/releases/core/opensearch/$ver/opensearch-min-$ver-linux-x64.tar.gz"
sha=$(pbs_prefetch_hash "$url")
pbs_emit_update "$ver" "$url" "$sha"
