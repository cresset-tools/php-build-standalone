#!/usr/bin/env bash
# mongodb, 2.5.x line.
# PECL REST lookup; PECL's own stability label is ignored (pbs_latest_pecl).
. "$(dirname "$0")/../../../scripts/update-lib.sh"

pbs_pecl_update mongodb '^2\.5\.'
