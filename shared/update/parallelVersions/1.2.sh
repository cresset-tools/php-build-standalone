#!/usr/bin/env bash
# parallel, 1.2.x line (ZTS builds only).
# PECL REST lookup; PECL's own stability label is ignored (pbs_latest_pecl).
. "$(dirname "$0")/../../../scripts/update-lib.sh"

pbs_pecl_update parallel '^1\.2\.'
