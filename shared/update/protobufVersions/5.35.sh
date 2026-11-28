#!/usr/bin/env bash
# protobuf, 5.35.x line. A new protobuf minor is a new key here, not a bump.
# PECL REST lookup; PECL's own stability label is ignored (pbs_latest_pecl).
. "$(dirname "$0")/../../../scripts/update-lib.sh"

pbs_pecl_update protobuf '^5\.35\.'
