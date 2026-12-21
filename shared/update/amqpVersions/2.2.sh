#!/usr/bin/env bash
# amqp, 2.2.x line: the default series (extensionMatrix) for 8.1-8.5.
# PECL REST lookup; PECL's own stability label is ignored (pbs_latest_pecl).
. "$(dirname "$0")/../../../scripts/update-lib.sh"

pbs_pecl_update amqp '^2\.2\.'
