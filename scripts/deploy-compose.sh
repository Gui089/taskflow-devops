#!/usr/bin/env bash
# Deploy local com Docker Compose (API + Prometheus).
# Uso: scripts/deploy-compose.sh [tag]      sem tag: build local da árvore atual
set -euo pipefail
cd "$(dirname "$0")/.."

TAG="${1:-local}"
[ -f .env ] || cp .env.example .env

if [ "$TAG" = "local" ]; then
  export TASKFLOW_IMAGE="taskflow:local" APP_VERSION="local"
  docker compose build api
else
  export TASKFLOW_IMAGE="ghcr.io/gui089/taskflow-devops:$TAG" APP_VERSION="$TAG"
  docker compose pull api
fi

docker compose up -d --wait
scripts/smoke-test.sh http://localhost:8000 "$APP_VERSION"
echo "API: http://localhost:8000/docs | Prometheus: http://localhost:9090"
