#!/usr/bin/env bash
# APCu, 5.2.x line: the series extensionMatrix gives PHP 8.6.
# PECL REST lookup; PECL's own stability label is ignored (pbs_latest_pecl).
. "$(dirname "$0")/../../../scripts/update-lib.sh"

pbs_pecl_update apcu '^5\.2\.'
