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
secret() { kubectl -n "$ns" get secret "$1" --ignore-not-found -o name; }
a=$(secret tm-api)
b=$(secret tm-db)
pvc=$(kubectl -n "$ns" get pvc data-tm-postgres-0 --ignore-not-found -o name)
if [[ -z "$a$b$pvc" ]]; then
  work=$(mktemp -d /dev/shm/tm.XXXXXXXX)
  trap 'rm -f "$work/db" "$work/api"; rmdir "$work"' EXIT
  { printf 'POSTGRES_PASSWORD='; openssl rand -hex 32; } > "$work/db"
  { printf 'POSTGRES_PASSWORD='; openssl rand -hex 32; printf 'SECRET_KEY='; openssl rand -hex 48; } > "$work/api"
  kubectl -n "$ns" create secret generic tm-db --from-env-file="$work/db"
  kubectl -n "$ns" create secret generic tm-api --from-env-file="$work/api"
elif [[ -z "$a" || -z "$b" ]]; then
  echo 'Secrets incomplets ou volume existant. Restaurer les secrets sans écraser la base.' >&2; exit 1
fi
kubectl -n "$ns" get secret tm-api tm-db -o json | jq -e 'all(.items[]; (.data.POSTGRES_PASSWORD|length)>0 and (.metadata.name!="tm-api" or (.data.SECRET_KEY|length)>0))' >/dev/null
kubectl apply -f - <<'YAML'
REMOTE
)
remote+=$'\n'"$(cat "argo/$stage.yaml")"$'\nYAML\n'
encoded=$(printf '%s' "$remote" | base64 -w0)
ssh -t "${ssh_opts[@]}" "sudo bash -c 'echo $encoded | base64 -d | bash -se -- $stage'"
