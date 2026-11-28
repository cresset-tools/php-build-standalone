#!/usr/bin/env bash
# libtiff, 4.x. Tags (v4.7.0) come from the GitLab repository rather than
# download.osgeo.org's directory index, which is flaky (it served HTTP 500
# when this was written); the tarball itself is still the osgeo one, as in
# sources.nix. RC tags are excluded by the pattern.
. "$(dirname "$0")/../../scripts/update-lib.sh"

tag=$(pbs_latest_git_tag https://gitlab.com/libtiff/libtiff.git '^v4\.[0-9]+\.[0-9]+$')
ver=$(pbs_strip_v "$tag")
url="https://download.osgeo.org/libtiff/tiff-$ver.tar.gz"
sha=$(pbs_prefetch_hash "$url")
pbs_emit_update "$ver" "$url" "$sha"
