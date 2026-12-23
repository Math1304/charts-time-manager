#!/usr/bin/env bash
# Observe availability during a deployment initiated separately through Git/Argo CD.
set -euo pipefail
case "${1:-}" in
  dev) h=dev.timemanager5.app; api=api-dev.timemanager5.app;;
  prod) h=timemanager5.app; api=api.timemanager5.app;;
  *) echo "Usage: bash smoke.sh dev|prod [seconds]"; exit 2;;
esac
seconds=${2:-180}
[[ $seconds =~ ^[1-9][0-9]*$ ]] || exit 2
end=$((SECONDS+seconds))
fail=0; count=0
while (( SECONDS < end )); do
  for url in "https://$h/" "https://$api/"; do
    count=$((count+1))
    if ! curl --fail --silent --show-error --max-time 5 -o /dev/null "$url"; then
      printf '%s FAILED %s\n' "$(date -Is)" "$url"
      fail=$((fail+1))
    fi
  done
  sleep 1
done
printf 'Requests: %d; failed: %d\n' "$count" "$fail"
(( fail == 0 ))
