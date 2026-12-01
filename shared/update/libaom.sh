#!/usr/bin/env bash
# libaom, 3.x. Release tarballs live in the aom-releases bucket, whose
# listing is an S3 XML index rather than an HTML one.
. "$(dirname "$0")/../../scripts/update-lib.sh"

ver=$(curl -fsSL https://storage.googleapis.com/aom-releases/ \
  | grep -oE 'libaom-3\.[0-9]+\.[0-9]+\.tar\.gz' \
  | sed -E 's/^libaom-(.*)\.tar\.gz$/\1/' \
  | pbs_pick_latest) || pbs_die "no libaom 3.x release in the aom-releases bucket"
url="https://storage.googleapis.com/aom-releases/libaom-$ver.tar.gz"
sha=$(pbs_prefetch_sha256 "$url")
pbs_emit_update "$ver" "$url" "$sha"
