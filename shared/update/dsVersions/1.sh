#!/usr/bin/env bash
# ds, 1.x line. Held below 2.0, which removed the 1.x classes.
# PECL REST lookup; PECL's own stability label is ignored (pbs_latest_pecl).
. "$(dirname "$0")/../../../scripts/update-lib.sh"

pbs_pecl_update ds '^1\.'
