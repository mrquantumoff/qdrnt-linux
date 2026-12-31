#!/bin/bash
# Checks what managed.sh does to files that an admin edited, deleted or never had.
# Run by lint.yml, needs no root.
set -euo pipefail
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export QDRNT_STATE="$tmp/state"
# shellcheck source=pkgbuilds/qdrnt-settings/managed.sh
source "$(dirname "${BASH_SOURCE[0]}")/managed.sh"

file="$tmp/etc/file"
expect() { # expect <what> <wanted> <actual>
    [[ "$2" == "$3" ]] || { echo "FAIL $1: wanted '$2', got '$3'" >&2; exit 1; }
    echo "ok   $1"
}

echo v1 | managed "$file"
expect "writes a missing file" v1 "$(<"$file")"
echo v2 | managed "$file"
expect "updates an unedited file" v2 "$(<"$file")"
echo mine > "$file"
echo v3 | managed "$file" >/dev/null
expect "keeps an edited file" mine "$(<"$file")"
expect "offers the new default" v3 "$(<"$QDRNT_STATE/new$file")"
unmanaged "$file"
expect "never removes an edited file" mine "$(<"$file")"
echo v4 | managed "$file" >/dev/null
expect "keeps an edited file that applies again" mine "$(<"$file")"
rm "$file"
echo v5 | managed "$file"
expect "respects a deleted file" no "$([[ -e "$file" ]] && echo yes || echo no)"
unmanaged "$file"
echo v6 | managed "$file"
expect "respects a deleted file that applies again" no "$([[ -e "$file" ]] && echo yes || echo no)"

echo mine > "$file.3"
echo v1 | managed "$file.3" >/dev/null
expect "takes over an unknown file" v1 "$(<"$file.3")"
expect "saves the unknown file" mine "$(<"$QDRNT_STATE/replaced$file.3")"

echo v1 | managed "$file.2"
unmanaged "$file.2"
expect "removes an unedited file" no "$([[ -e "$file.2" ]] && echo yes || echo no)"
echo v1 | managed "$file.2"
expect "writes it again when it applies again" v1 "$(<"$file.2")"

runs=0
step() { runs=$((runs + 1)); }
once step step
once step step
expect "runs a one-time step once" 1 "$runs"
