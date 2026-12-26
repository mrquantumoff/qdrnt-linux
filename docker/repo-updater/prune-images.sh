#!/bin/bash
# Remove the old image versions that newer pulls left untagged on the host, once
# the weekly update is over. Runs on the host, from cron, shortly after
# $QDRNT_DAY $QDRNT_TIME: the updater runs AUR build scripts, so it must not get
# the Docker socket. Images that are tagged or used by a container are kept.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

echo "[$(date "+%F %T %Z")] waiting for the update to finish"
# update-loop holds this lock while it publishes.
docker compose exec -T repo-updater flock --wait 21600 /var/lib/qdrnt-repo/lock true \
    || { echo "the updater is not running, or still busy after 6 hours: not pruning" >&2; exit 1; }
echo "[$(date "+%F %T %Z")] pruning"
docker image prune --force
