#!/usr/bin/env bash
# Xdebug 3.6.x line, which extensionMatrix gives PHP 8.6. Pinned on
# 3.6.0alpha1 because no stable 3.6 exists yet; git tags (not GitHub
# releases, which xdebug does not mark as prereleases consistently) so the
# pin can follow later alphas/betas/RCs to the final, and only finals after.
. "$(dirname "$0")/../../../scripts/update-lib.sh"

tag=$(git ls-remote --tags --refs https://github.com/xdebug/xdebug.git \
  | awk -F/ '{print $NF}' | grep -E '^3\.6\.[0-9]+([a-zA-Z]+[0-9]*)?$' | pbs_pick_latest) \
  || pbs_die "no xdebug 3.6 tag"
ver="$tag"
url="https://xdebug.org/files/xdebug-$ver.tgz"
sha=$(pbs_prefetch_hash "$url")
pbs_emit_update "$ver" "$url" "$sha"
