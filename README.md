# TaskFlow — DevOps na Prática

API REST de gerenciamento de tarefas usada como objeto do projeto da disciplina
**DevOps na Prática**. O foco é a automação ao redor da aplicação:

- **Fase 1:** integração contínua e infraestrutura como código.
- **Fase 2:** entrega contínua, containers e orquestração, monitoramento, logging e segurança.

[![CI/CD](../../actions/workflows/ci.yml/badge.svg)](../../actions/workflows/ci.yml)

## Estrutura

```
app/                  API FastAPI (rotas, modelos, repositório em memória, observabilidade)
tests/                Testes automatizados (pytest)
Dockerfile            Imagem multi-stage, não root, com HEALTHCHECK
docker-compose.yml    Ambiente local: API + Prometheus
k8s/                  Manifests Kubernetes (staging)
monitoring/           Configuração do Prometheus e regras de alerta
scripts/              Scripts de deploy (compose, Kubernetes, EC2) e smoke test
.github/workflows/    Pipeline de CI/CD (GitHub Actions)
infra/terraform/      Provisionamento AWS (VPC, ECR, EC2, IAM, OIDC)
docs/                 Documentação das fases
```

## Rodando localmente

```bash
python -m venv .venv && source .venv/bin/activate
pip install -r requirements-dev.txt
pytest                         # testes + cobertura (mínimo 90%)
uvicorn app.main:app --reload  # http://localhost:8000/docs
```

Com Docker Compose (API + Prometheus, com smoke test no final):

```bash
scripts/deploy-compose.sh            # build local
scripts/deploy-compose.sh <sha>      # imagem publicada pelo pipeline no GHCR
```

API em http://localhost:8000/docs, Prometheus em http://localhost:9090.

Em Kubernetes (qualquer cluster; localmente com `kind create cluster`):

```bash
scripts/deploy-k8s.sh ghcr.io/gui089/taskflow-devops:<sha> <sha>
```

O script aplica os manifests, espera o rolling update, roda o smoke test e, se qualquer
etapa falhar, executa `kubectl rollout undo` e sai com erro.

## Endpoints

| Método | Rota            | Descrição                                  |
|--------|-----------------|--------------------------------------------|
| GET    | /health         | Health check com versão e ambiente          |
| GET    | /metrics        | Métricas Prometheus (requisições e latência por rota) |
| GET    | /tasks          | Lista tarefas (filtro opcional `?status=`) |
| POST   | /tasks          | Cria tarefa                                |
| GET    | /tasks/{id}     | Busca tarefa                               |
| PATCH  | /tasks/{id}     | Atualiza título, descrição ou status       |
| DELETE | /tasks/{id}     | Remove tarefa                              |

Regra de negócio: uma tarefa `done` só pode voltar para `doing`, nunca direto para `todo` (409).

## Pipeline de CI/CD

```
PR ou push ─┬─ lint-and-test  ruff, pytest (cobertura ≥ 90%), pip-audit
            └─ iac            terraform validate, Trivy config (Terraform, K8s, Dockerfile)
                 │
               build          imagem, smoke test, Trivy image, SBOM
                 │            └─ main: push no GHCR (tag = SHA do commit)
                 │
 só na main    deploy-staging Kubernetes (kind) com rolling update, smoke test e rollback
                 │
               deploy-production  aprovação manual → ECR → EC2 via SSM, com rollback
```

Em pull request o pipeline para no `build`: nada é publicado nem implantado.
A mesma imagem (mesmo digest) atravessa staging e produção; nada é reconstruído no caminho.

### Ativando a produção

O job `deploy-production` fica como *skipped* até a infraestrutura existir:

1. `terraform apply` em `infra/terraform` (cria também a role OIDC de deploy).
2. No GitHub, crie o environment `production` com *required reviewers*.
3. Em variáveis do repositório: `AWS_DEPLOY_ROLE_ARN` (output `github_deploy_role_arn`),
   `AWS_REGION`, `ECR_REPOSITORY` (`taskflow-dev`), `EC2_INSTANCE_ID` e `PRODUCTION_URL`
   (output `api_url`).

Nenhuma chave AWS fica guardada no GitHub: o pipeline troca o token OIDC do job por
credenciais temporárias, e a role só aceita o environment `production` deste repositório.

## Monitoramento e logging

- **Logs:** uma linha JSON por requisição (`request_id`, rota, status, duração em ms). O
  `X-Request-ID` recebido é propagado na resposta, ou gerado quando ausente.
- **Métricas:** `taskflow_http_requests_total` e `taskflow_http_request_duration_seconds`,
  rotuladas pelo template da rota (`/tasks/{task_id}`), não pelo path cru.
- **Alertas** (`monitoring/alerts.yml`): API fora do ar, taxa de 5xx acima de 5% e p95 acima de 500 ms.

## Segurança

- Dependências auditadas pelo `pip-audit`; imagem e IaC verificadas pelo Trivy (falha em HIGH/CRITICAL).
- Riscos aceitos ficam em `.trivyignore`, cada um com justificativa e condição de saída.
- Container não root, filesystem somente leitura, sem capabilities, Pod Security `restricted`.
- Tags do ECR imutáveis; deploy em produção sem credencial fixa (OIDC).
- Dependabot para pip, Docker e GitHub Actions.

## Infraestrutura (Terraform)

```bash
cd infra/terraform
cp backend.hcl.example backend.hcl          # preencha o bucket de estado
cp terraform.tfvars.example terraform.tfvars
terraform init -backend-config=backend.hcl
terraform plan
terraform apply
```

Recursos: VPC com 2 subnets públicas, Internet Gateway, Security Group (apenas a porta da API),
repositório ECR com scan on push, role IAM com acesso de leitura ao ECR e SSM, e uma EC2
(Amazon Linux 2023, IMDSv2, disco criptografado) que sobe o container via `user_data`.
