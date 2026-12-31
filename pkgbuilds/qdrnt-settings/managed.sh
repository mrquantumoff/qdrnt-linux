# shellcheck shell=bash
# Files qdrnt writes outside its package, because their content depends on what
# is installed. A hash of each written file tells an admin's edit from our own
# older version: edited and deleted files are left alone.
#   $state/files          <sha256> <path> of everything written
#   $state/replaced/PATH  what was at PATH before qdrnt-settings managed it
#   $state/new/PATH       the current default of a file the admin has edited
#   $state/done/NAME      one-time steps that already ran
state="${QDRNT_STATE:-/var/lib/qdrnt}"
mkdir -p "$state"
touch "$state/files"

log() { echo "[qdrnt-settings] $*"; }
has_pkg() { pacman -Qq "$1" &>/dev/null; }

hash_of() { sha256sum "$1" | cut -d' ' -f1; }
recorded() { awk -v p="$1" '$2 == p { print $1 }' "$state/files"; }
record() { # record <path> [hash]; no hash forgets the path
    local rest
    rest="$(awk -v p="$1" '$2 != p' "$state/files")"
    { [[ -z "$rest" ]] || echo "$rest"; [[ -z "${2:-}" ]] || echo "$2 $1"; } > "$state/files.tmp"
    mv "$state/files.tmp" "$state/files"
}

# managed <path> [mode]: converge <path> to the content on stdin.
managed() {
    local path="$1" mode="${2:-644}" tmp new old
    tmp="$(mktemp "$state/tmp.XXXXXX")"
    cat > "$tmp"
    new="$(hash_of "$tmp")"
    old="$(recorded "$path")"
    if [[ ! -e "$path" && -n "$old" ]]; then
        rm "$tmp"
        return
    fi
    if [[ -e "$path" && "$(hash_of "$path")" != "$new" ]]; then
        if [[ -z "$old" ]]; then
            log "$path: the previous version is in $state/replaced"
            mkdir -p "$(dirname "$state/replaced$path")"
            cp -p "$path" "$state/replaced$path"
        elif [[ "$(hash_of "$path")" != "$old" ]]; then
            log "$path was edited, the new default is in $state/new"
            install -Dm644 "$tmp" "$state/new$path"
            rm "$tmp"
            return
        fi
    fi
    rm -f "$state/new$path"
    install -Dm"$mode" "$tmp" "$path"
    rm "$tmp"
    record "$path" "$new"
}

# unmanaged <path>: remove a file that no longer applies. One that was edited or deleted
# stays on record, so that it is left alone when it applies again.
unmanaged() {
    local old
    old="$(recorded "$1")"
    [[ -n "$old" ]] || return 0
    if [[ -e "$1" && "$(hash_of "$1")" == "$old" ]]; then
        rm "$1"
        record "$1"
    fi
}

# once <name> <command...>: a default that must not come back when turned off.
once() {
    [[ ! -e "$state/done/$1" ]] || return 0
    if "${@:2}"; then
        mkdir -p "$state/done"
        touch "$state/done/$1"
    else
        log "$1 failed"
    fi
}
