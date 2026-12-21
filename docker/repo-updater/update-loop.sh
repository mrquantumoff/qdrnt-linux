#!/bin/bash
# Update the [qdrnt] repo once a week, on $QDRNT_DAY at $QDRNT_TIME in the
# timezone $TZ (default: Monday 05:00 Europe/Istanbul). Starting the container
# does not trigger a run. A failed run is logged and retried the next week.
# "update-loop --once" runs right now and returns the exit code.
#
# Takes the variables of scripts/publish-repo.sh, plus:
#   QDRNT_GPG_KEY_FILE  file with the armored private signing key
#   QDRNT_GIT_URL, QDRNT_GIT_BRANCH  where PKGBUILDs and scripts come from
set -uo pipefail

export TZ="${TZ:-Europe/Istanbul}"
day="${QDRNT_DAY:-Monday}"
time="${QDRNT_TIME:-05:00}"
git_url="${QDRNT_GIT_URL:-https://github.com/mrquantumoff/qdrnt-linux.git}"
branch="${QDRNT_GIT_BRANCH:-main}"
src=/var/lib/qdrnt-repo/src

log() { echo "[$(date "+%F %T %Z")] $*"; }

if [[ -n "${QDRNT_GPG_KEY_FILE:-}" ]]; then
    QDRNT_GPG_KEY="$(<"$QDRNT_GPG_KEY_FILE")" || exit 1
    export QDRNT_GPG_KEY
fi

# Epoch time of the next scheduled run.
next_run() {
    local next
    next="$(date -d "$day $time" +%s)" || return 1
    ((next > $(date +%s))) || next="$(date -d "$day +7 days $time" +%s)"
    echo "$next"
}

update() {
    if [[ ! -d "$src/.git" ]]; then
        rm -rf "$src"
        git clone --quiet --depth 1 --branch "$branch" "$git_url" "$src" || return 1
    fi
    git -C "$src" fetch --quiet --depth 1 origin "$branch" \
        && git -C "$src" reset --quiet --hard FETCH_HEAD \
        && git -C "$src" submodule --quiet sync \
        && git -C "$src" submodule --quiet update --init --force --depth 1 calamares || return 1

    # Build against current libraries.
    timeout --kill-after=1m 30m pacman -Syu --noconfirm >/tmp/pacman.log 2>&1 || { tail -n 20 /tmp/pacman.log; return 1; }

    # A hung build must not stop updates for good.
    timeout --kill-after=1m "${QDRNT_TIMEOUT:-4h}" bash "$src/scripts/publish-repo.sh"
    local rc=$?
    rm -rf /var/cache/pacman/pkg/* /var/tmp/qdrnt-pkgbuild.*
    return "$rc"
}

# Never two runs at once, e.g. a manual --once during the scheduled one.
run() (
    flock -n 9 || { log "another update is running"; exit 1; }
    update
) 9>/var/lib/qdrnt-repo/lock

case "${1:-}" in
    --once) run; exit ;;
    --next) next="$(next_run)" && date -d "@$next"; exit ;;
esac

while true; do
    next="$(next_run)" || { log "bad QDRNT_DAY or QDRNT_TIME: $day $time"; exit 1; }
    log "next update: $(date -d "@$next" "+%A %F %T %Z")"
    sleep "$((next - $(date +%s)))"
    log "updating"
    if run; then log "done"; else log "update failed, retrying next week"; fi
done
