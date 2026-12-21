#!/usr/bin/env bash
# APCu, 5.1.x line: the default series (extensionMatrix) for 8.1-8.5.
# PECL REST lookup; PECL's own stability label is ignored (pbs_latest_pecl).
. "$(dirname "$0")/../../../scripts/update-lib.sh"

pbs_pecl_update apcu '^5\.1\.'
