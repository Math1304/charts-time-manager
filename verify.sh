#!/usr/bin/env bash
set -euo pipefail
case "${1:-}" in
  dev) h=dev.timemanager5.app; api=api-dev.timemanager5.app;;
  prod) h=timemanager5.app; api=api.timemanager5.app;;
  *) echo 'bash verify.sh dev|prod'; exit 2;;
esac
ssh -t -i ~/.ssh/time-manager mathieu@109.199.118.216 "sudo bash -ec 'export KUBECONFIG=/etc/rancher/k3s/k3s.yaml; for x in statefulset/tm-postgres deployment/tm-backend deployment/tm-frontend; do kubectl -n tm-$1 rollout status \$x --timeout=180s; done; for x in frontend backend; do test \$(kubectl -n tm-$1 get deployment tm-\$x -o jsonpath=\"{.status.availableReplicas}\") -ge 2; done; kubectl -n tm-$1 get pods,pvc,ingress,pdb; kubectl -n tm-$1 exec tm-postgres-0 -- pg_isready -U postgres -d time_manager'"
curl -fsS --max-time 15 "https://$h/" | grep -i '<html'
curl -fsS --max-time 15 "https://$api/" | grep 'Time Manager'
for path in me api/teams; do
  code=$(curl -sS --max-time 15 -o /dev/null -w '%{http_code}' "https://$h/$path")
  echo "$path $code"
  [[ $code == 401 || $code == 403 ]]
done
