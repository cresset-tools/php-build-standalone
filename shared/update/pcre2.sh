#!/usr/bin/env bash
# PCRE2, 10.x. Release tags are pcre2-<ver>; RC tags are not releases.
. "$(dirname "$0")/../../scripts/update-lib.sh"

tag=$(pbs_latest_github_release PCRE2Project/pcre2 '^pcre2-10\.[0-9]+$')
ver="${tag#pcre2-}"
url="https://github.com/PCRE2Project/pcre2/releases/download/$tag/pcre2-$ver.tar.gz"
sha=$(pbs_prefetch_hash "$url")
pbs_emit_update "$ver" "$url" "$sha"
