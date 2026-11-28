#!/usr/bin/env bash
# ssh2, 1.6.x line.
# PECL REST lookup; PECL's own stability label is ignored (pbs_latest_pecl).
. "$(dirname "$0")/../../../scripts/update-lib.sh"

pbs_pecl_update ssh2 '^1\.6\.'
