#!/usr/bin/env bash
# Erlang/OTP, 27.x only: OTP 27 is the LTS line RabbitMQ 4.2 supports (see
# sources.nix), and a new OTP major is a manual change. Git tags rather than
# the releases page, which interleaves three OTP branches.
. "$(dirname "$0")/../../scripts/update-lib.sh"

tag=$(pbs_latest_git_tag https://github.com/erlang/otp.git '^OTP-27(\.[0-9]+)+$')
ver="${tag#OTP-}"
url="https://github.com/erlang/otp/releases/download/$tag/otp_src_$ver.tar.gz"
sha=$(pbs_prefetch_hash "$url")
pbs_emit_update "$ver" "$url" "$sha"
