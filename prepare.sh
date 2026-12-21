#!/usr/bin/env bash
# À lancer depuis WSL, à côté du répertoire argo.
set -euo pipefail
cd "$(dirname "$0")"
stage=${1:-}
[[ $stage == dev || $stage == prod ]] || { echo 'bash prepare.sh dev|prod'; exit 2; }
ssh_opts=(-i ~/.ssh/time-manager -o IdentitiesOnly=yes -o StrictHostKeyChecking=yes mathieu@109.199.118.216)
# Le script est transmis sans secret. Les mots de passe naissent sur le VPS.
remote=$(cat <<'REMOTE'
set -euo pipefail
umask 077
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
ns="tm-$1"
[[ $(hostname) == tm-prod-01 ]]
kubectl -n "$ns" get secret harbor-pull "$ns-tls" >/dev/null
kubectl -n "$ns" wait "certificate/$ns-tls" --for=condition=Ready --timeout=45s
for n in tm-api tm-db harbor-pull; do
  kubectl -n "$ns" wait "vaultstaticsecret/vso-$n" --for=condition=Ready --timeout=90s
done
kubectl -n "$ns" get secret tm-api tm-db -o json | jq -e 'all(.items[]; (.data.POSTGRES_PASSWORD|length)>0 and (.metadata.name!="tm-api" or (.data.SECRET_KEY|length)>0))' >/dev/null
kubectl apply -f - <<'YAML'
REMOTE
)
remote+=$'\n'"$(cat "argo/$stage.yaml")"$'\nYAML\n'
encoded=$(printf '%s' "$remote" | base64 -w0)
ssh -t "${ssh_opts[@]}" "sudo bash -c 'echo $encoded | base64 -d | bash -se -- $stage'"
