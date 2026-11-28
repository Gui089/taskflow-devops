#!/usr/bin/env bash
# Valida um ambiente recém-implantado: saúde, versão esperada e um fluxo CRUD real.
# Uso: scripts/smoke-test.sh <base_url> <versao_esperada>
set -euo pipefail

BASE_URL="${1:?informe a URL base, ex.: http://localhost:8000}"
EXPECTED_VERSION="${2:?informe a versão esperada (tag da imagem)}"

fail() { echo "SMOKE FALHOU: $*" >&2; exit 1; }

for _ in $(seq 1 30); do
  curl -fsS "$BASE_URL/health" >/dev/null 2>&1 && break
  sleep 2
done

health=$(curl -fsS "$BASE_URL/health") || fail "/health não respondeu"
version=$(echo "$health" | python3 -c 'import json,sys; print(json.load(sys.stdin)["version"])')
[ "$version" = "$EXPECTED_VERSION" ] || fail "versão em execução '$version', esperada '$EXPECTED_VERSION'"

id=$(curl -fsS -X POST "$BASE_URL/tasks" -H 'Content-Type: application/json' \
  -d '{"title":"smoke test"}' | python3 -c 'import json,sys; print(json.load(sys.stdin)["id"])') \
  || fail "POST /tasks"
curl -fsS "$BASE_URL/tasks/$id" >/dev/null || fail "GET /tasks/$id"

status=$(curl -s -o /dev/null -w '%{http_code}' -X PATCH "$BASE_URL/tasks/$id" \
  -H 'Content-Type: application/json' -d '{"status":"done"}')
[ "$status" = "200" ] || fail "PATCH para done retornou $status"
status=$(curl -s -o /dev/null -w '%{http_code}' -X PATCH "$BASE_URL/tasks/$id" \
  -H 'Content-Type: application/json' -d '{"status":"todo"}')
[ "$status" = "409" ] || fail "regra done -> todo deveria dar 409, deu $status"

curl -fsS -X DELETE "$BASE_URL/tasks/$id" >/dev/null || fail "DELETE /tasks/$id"
curl -fsS "$BASE_URL/metrics" | grep -q taskflow_http_requests_total || fail "/metrics sem métricas da API"

echo "Smoke test OK: $BASE_URL rodando a versão $version"
