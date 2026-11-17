# TaskFlow — DevOps na Prática (Fase 1)

API REST de gerenciamento de tarefas usada como objeto do projeto da disciplina
**DevOps na Prática**. O foco da Fase 1 é a automação ao redor da aplicação:
pipeline de integração contínua e infraestrutura como código.

[![CI](../../actions/workflows/ci.yml/badge.svg)](../../actions/workflows/ci.yml)

## Estrutura

```
app/                  API FastAPI (rotas, modelos, repositório em memória)
tests/                Testes automatizados (pytest)
Dockerfile            Imagem da aplicação
.github/workflows/    Pipeline de CI (GitHub Actions)
infra/terraform/      Provisionamento AWS (VPC, ECR, EC2, IAM)
docs/                 Documentação de planejamento
```

## Rodando localmente

```bash
python -m venv .venv && source .venv/bin/activate
pip install -r requirements-dev.txt
pytest                         # testes + cobertura (mínimo 90%)
uvicorn app.main:app --reload  # http://localhost:8000/docs
```

Com Docker:

```bash
docker build -t taskflow .
docker run -p 8000:8000 taskflow
```

## Endpoints

| Método | Rota            | Descrição                                  |
|--------|-----------------|--------------------------------------------|
| GET    | /health         | Health check usado pelo smoke test e pela infra |
| GET    | /tasks          | Lista tarefas (filtro opcional `?status=`) |
| POST   | /tasks          | Cria tarefa                                |
| GET    | /tasks/{id}     | Busca tarefa                               |
| PATCH  | /tasks/{id}     | Atualiza título, descrição ou status       |
| DELETE | /tasks/{id}     | Remove tarefa                              |

Regra de negócio: uma tarefa `done` só pode voltar para `doing`, nunca direto para `todo` (409).

## Pipeline de CI

Disparado em push e pull request para `main`:

1. **lint-and-test** — `ruff` (lint + formatação) e `pytest` com cobertura mínima de 90%; relatórios JUnit e de cobertura publicados como artefato.
2. **docker** — build da imagem e smoke test do container via `/health`.
3. **terraform** — `fmt -check`, `init -backend=false` e `validate`.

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
