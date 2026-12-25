#!/bin/bash
# Sign an ISO: writes <iso>.sig next to it and verifies it against the public
# key people download (keys/qdrnt-iso.asc), so a wrong key can't go unnoticed.
# Usage: ISO_GPG_KEY=<armored private key> scripts/sign-iso.sh <iso>
set -euo pipefail

iso="$1"
public_key="$(dirname "${BASH_SOURCE[0]}")/../keys/qdrnt-iso.asc"
: "${ISO_GPG_KEY:?the armored private ISO signing key}"

GNUPGHOME="$(mktemp -d)"
export GNUPGHOME
trap 'gpgconf --kill all; rm -rf "$GNUPGHOME"' EXIT

gpg --batch --quiet --import <<<"$ISO_GPG_KEY"
gpg --batch --yes --detach-sign --output "$iso.sig" "$iso"
gpg --batch --quiet --dearmor < "$public_key" > "$GNUPGHOME/public.gpg"
gpgv --keyring "$GNUPGHOME/public.gpg" "$iso.sig" "$iso"
