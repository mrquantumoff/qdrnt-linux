#!/bin/bash
# Publish an ISO to the qdrnt-repo bucket as qdrnt-latest.iso, with its checksum and
# signature next to it. Each run replaces the one before, so only the newest is served:
#   https://s3.usequadrant.dev/qdrnt-repo/qdrnt-latest.iso
#
# Usage: scripts/publish-iso.sh <iso>   (signed: <iso>.sig exists)
# Needs rclone. Environment: see lib-s3.sh.
set -euo pipefail

iso="$1"
name=qdrnt-latest.iso
[[ -f "$iso" && -f "$iso.sig" ]] || { echo "no $iso, or it is not signed" >&2; exit 1; }

# shellcheck source=scripts/lib-s3.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib-s3.sh"

sum="$(sha256sum "$iso" | cut -d' ' -f1)"

# The server swaps the file once it has all of it, so a download that starts
# during the upload still gets the old ISO.
rclone copyto --ignore-times "$iso" "s3:$bucket/$name"
rclone copyto --ignore-times "$iso.sig" "s3:$bucket/$name.sig"
echo "$sum  $name" | rclone rcat "s3:$bucket/$name.sha256"

size="$(rclone lsjson "s3:$bucket/$name" | grep -oP '"Size":\K[0-9]+')"
[[ "$size" == "$(stat -Lc %s "$iso")" ]] || { echo "the bucket has $size bytes of $iso" >&2; exit 1; }
echo "==> published $name ($sum)"
