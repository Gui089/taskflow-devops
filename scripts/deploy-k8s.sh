#!/usr/bin/env bash
# Deploy no Kubernetes com rolling update e rollback automático.
# Uso: scripts/deploy-k8s.sh <imagem> <versao>
#   ex.: scripts/deploy-k8s.sh ghcr.io/gui089/taskflow-devops:3f2c1ab 3f2c1ab
set -euo pipefail
cd "$(dirname "$0")/.."

IMAGE="${1:?informe a imagem completa (registro/nome:tag)}"
VERSION="${2:?informe a versão (normalmente o SHA do commit)}"
NS=taskflow
LOCAL_PORT="${LOCAL_PORT:-8080}"
ROLLOUT_TIMEOUT="${ROLLOUT_TIMEOUT:-120s}"

kubectl apply -f k8s/namespace.yaml -f k8s/configmap.yaml -f k8s/service.yaml
sed -e "s#__IMAGE__#$IMAGE#" -e "s#__VERSION__#\"$VERSION\"#" k8s/deployment.yaml | kubectl apply -f -
kubectl -n "$NS" annotate deployment/taskflow kubernetes.io/change-cause="deploy $VERSION" --overwrite

rollback() {
  echo "::error::Deploy de $VERSION falhou, revertendo para a revisão anterior" >&2
  kubectl -n "$NS" rollout undo deployment/taskflow || true
  kubectl -n "$NS" rollout status deployment/taskflow --timeout=120s || true
  exit 1
}

kubectl -n "$NS" rollout status deployment/taskflow --timeout="$ROLLOUT_TIMEOUT" || rollback

kubectl -n "$NS" port-forward service/taskflow "$LOCAL_PORT:80" >/dev/null 2>&1 &
PF_PID=$!
trap 'kill $PF_PID 2>/dev/null || true' EXIT
scripts/smoke-test.sh "http://localhost:$LOCAL_PORT" "$VERSION" || rollback

kubectl -n "$NS" rollout history deployment/taskflow
