#!/usr/bin/env bash
# Remove the Docker images of finished trials, so that a run does not fill the disk.
#
#   clean-images.sh JOBS_DIR            once
#   clean-images.sh --watch JOBS_DIR    every minute, until stopped
#
# A trial is finished when its directory has a result.json. Its images are named after the
# directory in lower case: NAME-main and NAME-pier-egress-proxy. Base images are kept.
set -u
watch=false; [ "${1:-}" = --watch ] && { watch=true; shift; }
jobs=${1:?usage: clean-images.sh [--watch] JOBS_DIR}
once() {
  for r in "$jobs"/*/*__*/result.json; do
    [ -e "$r" ] || continue
    t=$(basename "$(dirname "$r")" | tr '[:upper:]' '[:lower:]')
    for i in "$t-main" "$t-pier-egress-proxy"; do
      docker image inspect "$i" >/dev/null 2>&1 && docker rmi "$i" >/dev/null 2>&1
    done
  done
}
once
while $watch; do sleep 60; once; done
