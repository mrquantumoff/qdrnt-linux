#!/bin/bash
# Update the repo right now, then remove old image versions like the weekly cron
# job does. Runs on the host. Returns the exit code of the update.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")" || exit 1

docker compose exec -T repo-updater update-loop --once
rc=$?
./prune-images.sh || echo "pruning old images failed" >&2
exit "$rc"
