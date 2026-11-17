# Documentação de Planejamento — TaskFlow (Fase 1)

Repositório: https://github.com/Gui089/taskflow-devops

## a) Descrição do projeto, objetivos e requisitos

**Descrição.** O TaskFlow é uma API REST de gerenciamento de tarefas (criar, listar, filtrar,
atualizar status e remover). A aplicação é propositalmente simples: o objeto de estudo é o
ciclo de entrega ao redor dela, ou seja, o que acontece entre o `git push` e a aplicação rodando
na nuvem.

**Objetivos da Fase 1**
1. Todo push ou pull request na `main` passa por validação automática (lint, testes, build).
2. Nenhuma mudança com teste quebrado ou cobertura abaixo de 90% entra na `main`.
3. A infraestrutura AWS é descrita em código, versionada e reproduzível com um `terraform apply`.
4. Deixar a base pronta para a Fase 2 (entrega contínua: push da imagem no ECR e deploy).

**Requisitos funcionais**
- RF01 Criar tarefa com título (1 a 120 caracteres) e descrição opcional.
- RF02 Listar tarefas, com filtro opcional por status (`todo`, `doing`, `done`).
- RF03 Consultar, atualizar parcialmente e remover uma tarefa por id.
- RF04 Uma tarefa concluída só pode voltar para `doing`; `done → todo` retorna 409.
- RF05 Endpoint `/health` com status e versão, usado por smoke test e monitoramento.

**Requisitos não funcionais**
- RNF01 Aplicação empacotada em container, executando como usuário não root.
- RNF02 Pipeline de CI com feedback em poucos minutos por push.
- RNF03 Cobertura de testes mínima de 90%, verificada pelo pipeline.
- RNF04 Infraestrutura com o menor acesso necessário: sem SSH, só a porta da API exposta.
- RNF05 Estado do Terraform remoto (S3) com lock (DynamoDB), nunca versionado no Git.

**Stack:** Python 3.12, FastAPI, pytest, ruff, Docker, GitHub Actions, Terraform, AWS.

## b) Plano de integração contínua

**Estratégia de branches.** Trunk-based: a `main` é sempre entregável. Trabalho em branches
curtas (`feat/*`, `fix/*`) integradas por pull request; o CI precisa passar antes do merge
(regra de proteção da branch).

**Gatilhos.** `push` e `pull_request` para `main`, além de execução manual
(`workflow_dispatch`). Execuções antigas da mesma branch são canceladas (`concurrency`).

**Etapas do pipeline (`.github/workflows/ci.yml`)**

| Job | O que faz | Falha quando |
|-----|-----------|--------------|
| lint-and-test | `ruff check`, `ruff format --check`, `pytest` com cobertura; publica JUnit e coverage como artefato | erro de lint/formatação, teste quebrado ou cobertura < 90% |
| docker (depende do anterior) | build da imagem e smoke test do container chamando `/health` | build quebra ou container não responde em 20 s |
| terraform (em paralelo) | `terraform fmt -check`, `init -backend=false`, `validate` | código fora do padrão ou configuração inválida |

**Testes automatizados.** Testes de API com `TestClient` cobrindo o caminho principal e os
casos que quebram de verdade: validação de entrada (422), recurso inexistente (404), transição
de status proibida (409), ids não reaproveitados após exclusão e atualização parcial que
preserva os demais campos.

**Feedback.** Status no PR e no commit, badge no README, relatórios de teste baixáveis na
execução.

**Próxima fase (CD).** Após o merge na `main`: push da imagem com a tag do commit no ECR
(autenticação OIDC, sem chave fixa), `terraform plan` em PR e `apply` com aprovação manual.

## c) Especificação da infraestrutura

Provedor: **AWS**, região `us-east-1`, ambiente `dev`. Ferramenta: **Terraform** (provider AWS 5.x).

| Recurso | Especificação | Motivo |
|---------|---------------|--------|
| VPC | `10.20.0.0/16`, DNS habilitado | Rede isolada do projeto |
| Subnets públicas | 2 × /24 em AZs diferentes | Base para alta disponibilidade futura (ALB) |
| Internet Gateway + Route Table | rota `0.0.0.0/0` | Saída para internet e acesso à API |
| Security Group | entrada só na porta 8000/TCP; sem SSH | Menor superfície de ataque |
| ECR | scan on push, retenção das 10 imagens mais recentes | Registro privado das imagens |
| IAM Role + Instance Profile | `AmazonEC2ContainerRegistryReadOnly` + `AmazonSSMManagedInstanceCore` | Pull da imagem e acesso administrativo via SSM, sem chave |
| EC2 | `t3.micro` (free tier), Amazon Linux 2023, IMDSv2 obrigatório, EBS gp3 20 GB criptografado | Executa o container via `user_data` |
| Estado remoto | S3 (criptografado) + DynamoDB para lock | Trabalho em equipe sem corromper o estado |

**Saídas:** id da VPC, URL do ECR, id da instância e URL pública da API.

**Custos estimados (dev):** EC2 t3.micro e 20 GB de EBS dentro do free tier no primeiro ano;
ECR com poucas imagens custa centavos por mês.

**Evolução prevista:** ALB na frente de duas instâncias (ou ECS Fargate), HTTPS com ACM e
banco gerenciado (RDS) quando a aplicação deixar de usar armazenamento em memória.
