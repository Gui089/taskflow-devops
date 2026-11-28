#!/usr/bin/env bash
# Deploy em produção: troca o container na EC2 via SSM Run Command (sem SSH).
# Se o container novo não ficar saudável, volta a imagem anterior.
# Uso: scripts/deploy-ec2.sh <instance_id> <imagem_ecr> <versao>
set -euo pipefail

INSTANCE_ID="${1:?informe o id da instância}"
IMAGE="${2:?informe a imagem no ECR}"
VERSION="${3:?informe a versão}"
REGION="${AWS_REGION:-us-east-1}"
REGISTRY="${IMAGE%%/*}"

read -r -d '' REMOTE <<SCRIPT || true
set -euo pipefail
aws ecr get-login-password --region $REGION | docker login --username AWS --password-stdin $REGISTRY
docker pull $IMAGE
PREVIOUS=\$(docker inspect --format '{{.Config.Image}}' taskflow 2>/dev/null || true)
docker rm -f taskflow 2>/dev/null || true
docker run -d --name taskflow --restart unless-stopped -p 8000:8000 \
  -e APP_VERSION=$VERSION -e APP_ENV=prod $IMAGE
for i in \$(seq 1 30); do
  if curl -fsS http://localhost:8000/health | grep -q '"$VERSION"'; then echo "deploy ok"; exit 0; fi
  sleep 2
done
echo "container novo não ficou saudável" >&2
docker logs taskflow >&2 || true
if [ -n "\$PREVIOUS" ]; then
  docker rm -f taskflow
  docker run -d --name taskflow --restart unless-stopped -p 8000:8000 -e APP_ENV=prod \$PREVIOUS
  echo "rollback para \$PREVIOUS" >&2
fi
exit 1
SCRIPT

COMMAND_ID=$(aws ssm send-command --region "$REGION" \
  --instance-ids "$INSTANCE_ID" \
  --document-name AWS-RunShellScript \
  --comment "taskflow deploy $VERSION" \
  --parameters "$(python3 -c 'import json,sys; print(json.dumps({"commands": [sys.argv[1]]}))' "$REMOTE")" \
  --query Command.CommandId --output text)

aws ssm wait command-executed --region "$REGION" --command-id "$COMMAND_ID" --instance-id "$INSTANCE_ID" || true
RESULT=$(aws ssm get-command-invocation --region "$REGION" --command-id "$COMMAND_ID" --instance-id "$INSTANCE_ID")
echo "$RESULT" | python3 -c 'import json,sys; r=json.load(sys.stdin); print(r["StandardOutputContent"]); print(r["StandardErrorContent"], file=sys.stderr)'
STATUS=$(echo "$RESULT" | python3 -c 'import json,sys; print(json.load(sys.stdin)["Status"])')
[ "$STATUS" = "Success" ] || { echo "::error::deploy em produção terminou com status $STATUS" >&2; exit 1; }
