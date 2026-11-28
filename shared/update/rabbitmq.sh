#!/usr/bin/env bash
# RabbitMQ, 4.2.x only. Moving to another minor means re-checking the
# Erlang compatibility matrix (rabbitmq.com/docs/which-erlang), so that
# stays manual. The pin carries sha512 (PBS_HASH_ALGO).
. "$(dirname "$0")/../../scripts/update-lib.sh"

tag=$(pbs_latest_git_tag https://github.com/rabbitmq/rabbitmq-server.git '^v4\.2\.[0-9]+$')
ver=$(pbs_strip_v "$tag")
url="https://github.com/rabbitmq/rabbitmq-server/releases/download/$tag/rabbitmq-server-generic-unix-$ver.tar.xz"
sha=$(pbs_prefetch_hash "$url")
pbs_emit_update "$ver" "$url" "$sha"
