#!/usr/bin/env bash
# Run from a trusted host with kubectl and a configured GPG public recipient.
# Destination must be on an independent machine or mounted off-VPS storage.
set -euo pipefail
umask 077
ns=${1:-}; recipient=${2:-}; dest=${3:-}
[[ $ns == tm-dev || $ns == tm-prod ]] && [[ -n $recipient && -d $dest ]] || {
  echo "Usage: bash backup-offsite.sh tm-dev|tm-prod GPG_RECIPIENT OFFSITE_DIRECTORY"; exit 2;
}
out="$dest/$ns-$(date -u +%Y%m%dT%H%M%SZ).dump.gpg"
tmp="$(mktemp "$dest/.backup.XXXXXXXX")"
trap 'rm -f "$tmp"' EXIT
kubectl -n "$ns" exec tm-postgres-0 -- pg_dump -U postgres -Fc time_manager |
  gpg --batch --encrypt --recipient "$recipient" --output "$tmp" --yes
test -s "$tmp"
mv -n "$tmp" "$out"
printf 'Encrypted archive: %s\n' "$out"
