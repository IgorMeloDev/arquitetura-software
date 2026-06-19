# Sock Shop — Pipeline CI/CD do microsserviço *front-end* (EC2 + ECS)

**Disciplina:** DevOps e Arquitetura de Software
**Aluno:** Breno da Silva Rodrigues
**Projeto:** Evolução do Sock Shop (Weaveworks) — *Parte 3: Configuração de Pipeline CI/CD*
**Microsserviço escolhido:** `front-end` (Node.js, porta 8079)

> Pipeline completo de **Integração Contínua (CI)** e **Entrega Contínua (CD)** usando **GitHub Actions**, **Docker**, **Amazon ECR**, **Amazon EC2** (execução controlada / validação) e **Amazon ECS Fargate** (produção orquestrada).

---

## Sumário

1. [Visão geral](#1-visão-geral)
2. [Arquitetura adotada](#2-arquitetura-adotada)
3. [Justificativa técnica: EC2 + ECS](#3-justificativa-técnica-ec2--ecs)
4. [Pré-requisito AWS Academy (LMS)](#4-pré-requisito-aws-academy-lms)
5. [Estrutura do repositório](#5-estrutura-do-repositório)
6. [Pré-requisitos e configuração](#6-pré-requisitos-e-configuração)
7. [GitHub Secrets](#7-github-secrets)
8. [Como o pipeline funciona (CI e CD)](#8-como-o-pipeline-funciona-ci-e-cd)
9. [Comandos principais](#9-comandos-principais)
10. [Evidências de execução](#10-evidências-de-execução)
11. [Pontuação extra — serviços AWS complementares](#11-pontuação-extra--serviços-aws-complementares)
12. [Limitações e observações](#12-limitações-e-observações)
13. [Referências](#13-referências)

---

## 1. Visão geral

O **Sock Shop** é uma aplicação de referência em microsserviços. Nesta etapa, foi selecionado o microsserviço **`front-end`** (Node.js) para receber um pipeline automatizado que garante uma entrega **automatizada, previsível e reprodutível** de novas versões.

O fluxo, em uma frase: *um `git push` na branch principal executa testes, constrói uma imagem Docker, publica no Amazon ECR e entrega a nova versão em dois ambientes — uma instância EC2 (validação) e um serviço ECS Fargate (produção).*

---

## 2. Arquitetura adotada

```
                         ┌──────────────────────────┐
   git push (main) ─────▶│       GitHub Actions      │
                         │      (.github/workflows)  │
                         └────────────┬─────────────┘
                                      │
        ┌─────────────── CI ──────────┴──────────── CD ───────────────┐
        │                                                              │
        ▼                                                              ▼
  ┌───────────┐   ┌──────────────┐   ┌──────────────┐        ┌────────────────────┐
  │  test     │──▶│ build-and-   │──▶│ Amazon ECR    │        │  Substituição da   │
  │ (mocha)   │   │ push (Docker)│   │ (imagem :sha) │        │  versão anterior   │
  └───────────┘   └──────────────┘   └──────┬───────┘        └────────────────────┘
                                            │                          ▲
                          ┌─────────────────┴───────────────────┐      │
                          ▼                                      ▼      │
              ┌───────────────────────┐              ┌───────────────────────────┐
              │  CD 1 — Amazon EC2     │              │  CD 2 — Amazon ECS Fargate │
              │  (execução controlada) │              │  (produção orquestrada)    │
              │  docker pull + run     │              │  nova task def + update    │
              │  porta 80 → 8079       │              │  service (rolling deploy)  │
              └───────────────────────┘              └───────────────────────────┘
                          │                                      │
                          ▼                                      ▼
                 Smoke test HTTP 200                    Desired count, health
                 (validação rápida)                     check, logs no CloudWatch
```

**Papéis de cada peça**

| Componente | Papel na solução |
|---|---|
| **GitHub Actions** | Orquestra todo o fluxo CI/CD (build, testes, entrega). |
| **Docker** | Empacota o `front-end` em uma imagem imutável e reprodutível. |
| **Amazon ECR** | Registro privado das imagens versionadas (tag = commit SHA). |
| **Amazon EC2** | **Execução controlada**: um host Docker onde a nova imagem é validada rapidamente (smoke test) antes/junto da produção. |
| **Amazon ECS (Fargate)** | **Produção orquestrada**: mantém o serviço no ar (desired count), faz *rolling update* e health checks a cada nova versão. |
| **Amazon CloudWatch Logs** | Centraliza os logs das tasks ECS (observabilidade). |

---

## 3. Justificativa técnica: EC2 + ECS

> Esta seção responde ao item do enunciado: *"definir e justificar como a arquitetura é aplicada simultaneamente aos serviços EC2 e ECS, descrevendo as decisões técnicas, os limites de cada serviço e a relação entre a execução do container, o pipeline e a entrega."*

A mesma imagem Docker (publicada uma única vez no ECR) é entregue em **dois ambientes com propósitos diferentes e complementares**:

**Amazon EC2 — execução controlada (validação).**
Uma instância EC2 com Docker funciona como um ambiente de *homologação* simples e direto. No CD, o pipeline acessa a instância por SSH, faz `docker pull` da nova imagem e substitui o container em execução, fazendo um **smoke test** (HTTP 200 na porta 80). É o ambiente onde se valida, com baixo custo e total controle, se a imagem realmente sobe e responde.
*Limites:* é um único host, sem orquestração — não há auto-recuperação, balanceamento ou escalonamento automático. Se a instância cair, o serviço cai.

**Amazon ECS (Fargate) — produção orquestrada.**
O ECS é o **plano de orquestração**. A cada versão, o pipeline registra uma **nova revisão da task definition** (apontando para a imagem `:sha`) e atualiza o **service**, que executa um *rolling update*: sobe a nova task, valida a saúde e só então remove a antiga, mantendo o `desired count`. Com Fargate, não há servidores para gerenciar — a AWS provê a capacidade.
*Limites:* abstrai a camada de máquina (menos controle fino sobre o host); custo por task em execução.

**Relação entre os dois e com o pipeline.**
O EC2 cobre o que falta ao ECS isoladamente (um ponto de validação rápido, manual e barato) e o ECS cobre o que falta ao EC2 (orquestração, resiliência e entrega sem downtime). O **pipeline é o elo**: ele constrói **uma** imagem versionada e a promove para os dois ambientes a partir do mesmo commit, garantindo que *validação* e *produção* executam exatamente o mesmo artefato — daí a entrega ser **previsível e reprodutível**.

> **Alternativa considerada (ECS sobre EC2):** seria possível usar um único cluster ECS com *launch type* EC2 (instâncias EC2 como capacidade do cluster). Optou-se pelo modelo acima por separar de forma didática e objetiva os papéis de "execução controlada" (EC2) e "orquestração" (ECS Fargate), o que também gera evidências independentes de cada serviço.

---

## 4. Pré-requisito AWS Academy (LMS)

Antes do desenvolvimento, foram consultados os recursos do ambiente **AWS Academy** sobre computação, contêineres, ferramentas do desenvolvedor, EC2, ECS, microsserviços e CI/CD.

> ⚠️ **PREENCHA** a tabela abaixo com os cursos/módulos/laboratórios que **você** realmente acessou no LMS.

| Curso / Módulo / Laboratório consultado | Conteúdo | Relação com a arquitetura implementada |
|---|---|---|
| *(ex.)* AWS Academy Cloud Foundations — Módulo de Computação (EC2) | Instâncias EC2, AMIs, security groups | Base para configurar a instância de execução controlada (Docker host + SG na porta 80) |
| *(ex.)* AWS Academy Cloud Foundations — Containers | Conceitos de contêineres, ECS e ECR | Fundamentou o uso de ECR (registro) e ECS (orquestração) |
| *(ex.)* AWS Academy Cloud Architecting — ECS / Fargate | Cluster, task definition, service | Implementação do deploy de produção orquestrado |
| *(ex.)* Lab "Introduction to Amazon ECS" | Laboratório prático de ECS | Modelo para a task definition e o service Fargate |
| *(ex.)* Ferramentas do Desenvolvedor / CI-CD | Pipelines de integração e entrega | Estrutura do fluxo CI/CD reproduzido no GitHub Actions |

---

## 5. Estrutura do repositório

```
front-end/                         # repositório do microsserviço (fork do Sock Shop front-end)
├── .github/
│   └── workflows/
│       └── ci-cd.yml              # PIPELINE CI/CD (GitHub Actions)
├── ecs/
│   └── task-definition.json       # definição da task ECS Fargate
├── scripts/
│   ├── aws-setup.sh               # provisiona a infra (rodar 1x)
│   └── deploy-ec2.sh              # execução controlada manual no EC2
├── Dockerfile                     # empacotamento do front-end
├── .dockerignore
├── package.json / server.js / ... # código original do front-end
├── ROTEIRO_VIDEO.md               # roteiro da demonstração em vídeo
└── README.md                      # este arquivo
```

> **Como montar:** faça um *fork/clone* do repositório oficial do `front-end`
> (`https://github.com/microservices-demo/front-end`) e adicione a esta árvore os arquivos
> deste pacote, respeitando os caminhos indicados.

---

## 6. Pré-requisitos e configuração

### 6.1. Ferramentas
- Conta no **GitHub** (repositório do `front-end`).
- **AWS Academy Learner Lab** ativo (credenciais temporárias).
- **AWS CLI v2** na sua máquina (ou use o **AWS CloudShell** do laboratório).

### 6.2. Provisionar a infraestrutura (uma vez)
1. Inicie o **Learner Lab** e copie as credenciais (*AWS Details → AWS CLI*). Configure-as localmente (`~/.aws/credentials`), **incluindo o `aws_session_token`**.
2. Edite `scripts/aws-setup.sh` informando uma `SUBNET_ID` pública e um `SECURITY_GROUP_ID` que libere as portas **80** e **8079**.
3. Execute:
   ```bash
   bash scripts/aws-setup.sh
   ```
   Isso cria: repositório **ECR**, **log group** no CloudWatch, **cluster ECS**, **task definition** inicial (bootstrap com a imagem pública) e o **service** Fargate.

### 6.3. Preparar a instância EC2 (uma vez)
1. Suba uma instância **Amazon Linux 2023** (t2.micro/t3.micro), anexando o **LabInstanceProfile** (perfil de instância do Learner Lab) para acesso ao ECR.
2. Libere as portas **22** (SSH) e **80** (HTTP) no Security Group.
3. Instale Docker e AWS CLI (via *user data* ou manualmente):
   ```bash
   sudo dnf update -y
   sudo dnf install -y docker
   sudo systemctl enable --now docker
   sudo usermod -aG docker ec2-user
   # AWS CLI já vem na Amazon Linux 2023
   ```
4. Guarde a **chave privada (.pem)** e o **IP/DNS público** — irão para os GitHub Secrets.

### 6.4. Ajustar a task definition
Em `ecs/task-definition.json`, troque `<AWS_ACCOUNT_ID>` pelo **ID da sua conta** (12 dígitos).

---

## 7. GitHub Secrets

Em **Settings → Secrets and variables → Actions**, cadastre:

| Secret | Descrição |
|---|---|
| `AWS_ACCESS_KEY_ID` | Chave temporária do Learner Lab |
| `AWS_SECRET_ACCESS_KEY` | Segredo temporário do Learner Lab |
| `AWS_SESSION_TOKEN` | **Token de sessão** temporário (obrigatório no AWS Academy) |
| `AWS_ACCOUNT_ID` | ID da conta AWS (12 dígitos) |
| `EC2_HOST` | IP/DNS público da instância EC2 |
| `EC2_USER` | Usuário SSH (ex.: `ec2-user`) |
| `EC2_SSH_KEY` | Conteúdo da chave privada `.pem` |

> ⚠️ **Atenção (AWS Academy):** as credenciais do Learner Lab **expiram a cada sessão (~4h)**. Sempre que reabrir o laboratório, **atualize** `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY` e `AWS_SESSION_TOKEN` antes de rodar o pipeline.

---

## 8. Como o pipeline funciona (CI e CD)

Arquivo: `.github/workflows/ci-cd.yml`. Disparo: `push` na `main`/`master` (ou manual em *Run workflow*).

**CI — Integração Contínua**
- **`test`** — *checkout* + `yarn install` + `yarn test` (testes mocha) em container `node:10`.
- **`build-and-push`** — *checkout*, login no ECR, **build da imagem Docker** e **push** com duas tags: `:<commit-sha>` (rastreável) e `:latest`.

**CD — Entrega Contínua** (ambos dependem do `build-and-push`)
- **`deploy-ec2`** — conecta por SSH na instância EC2, faz `docker pull` da imagem `:sha`, **substitui** o container anterior e o executa (porta 80 → 8079). Evidência de **execução controlada**.
- **`deploy-ecs`** — injeta a imagem `:sha` na task definition (`render-task-definition`), registra a **nova revisão** e **atualiza o service** com `wait-for-service-stability` (rolling deploy). Evidência de **produção orquestrada**.

Mapa direto com o enunciado: *checkout, dependências, testes e build* (CI) → *substituição da versão anterior, execução do container atualizado e evidência de implantação em EC2 e ECS* (CD). ✔

---

## 9. Comandos principais

**Validação local (etapa auxiliar — opcional):**
```bash
docker build -t sock-shop-front-end:dev .
docker run -d --name front-end -p 8079:8079 sock-shop-front-end:dev
curl -I http://localhost:8079/        # deve responder HTTP 200
```

**Acompanhar o ECS:**
```bash
aws ecs describe-services --cluster sock-shop-cluster \
  --services front-end-service --region us-east-1 \
  --query "services[0].deployments"

aws ecs list-tasks --cluster sock-shop-cluster \
  --service-name front-end-service --region us-east-1
```

**Descobrir a URL pública da task Fargate:**
```bash
TASK=$(aws ecs list-tasks --cluster sock-shop-cluster --service-name front-end-service \
  --query "taskArns[0]" --output text --region us-east-1)
ENI=$(aws ecs describe-tasks --cluster sock-shop-cluster --tasks "$TASK" \
  --query "tasks[0].attachments[0].details[?name=='networkInterfaceId'].value" \
  --output text --region us-east-1)
aws ec2 describe-network-interfaces --network-interface-ids "$ENI" \
  --query "NetworkInterfaces[0].Association.PublicIp" --output text --region us-east-1
# Abra  http://<IP>:8079
```

---

## 10. Evidências de execução

> Capture estas evidências (prints/gravação) para a documentação e o vídeo. **PREENCHA** com seus arquivos/links.

- [ ] **GitHub Actions** com todos os jobs verdes (`test`, `build-and-push`, `deploy-ec2`, `deploy-ecs`).
- [ ] **Amazon ECR** mostrando a imagem com a tag do commit (`:sha`).
- [ ] **EC2**: saída de `docker ps` na instância + página do front-end em `http://<IP_EC2>/`.
- [ ] **ECS**: service com nova *task definition* (revisão N), eventos de *deployment* e task `RUNNING`.
- [ ] **App em produção**: front-end aberto em `http://<IP_FARGATE>:8079`.
- [ ] **CloudWatch Logs**: stream `/ecs/sock-shop-front-end` com logs da aplicação.
- [ ] **Nova versão**: alterar algo visível (ex.: título/rodapé), novo push e mostrar a mudança refletida após o pipeline (prova do CD).

*(Sugestão: salve as imagens numa pasta `docs/evidencias/` e referencie-as aqui.)*

---

## 11. Pontuação extra — serviços AWS complementares

Até **3,0 pontos** (máx. 1,0 por serviço, **com evidência e justificativa**). Sugestões já encaixadas nesta arquitetura:

| Serviço | Como foi aplicado | Justificativa arquitetural |
|---|---|---|
| **Amazon CloudWatch Logs** *(já incluso)* | A task ECS usa o driver `awslogs` (ver `task-definition.json`), enviando os logs para `/ecs/sock-shop-front-end`. | Observabilidade: logs centralizados para diagnóstico do microsserviço em produção. |
| **Application Load Balancer (ALB)** *(opcional)* | Criar um ALB + target group (porta 8079, health check em `/`) e associar ao service ECS. | Entrega sem downtime, URL estável e *health check* ativo — reforça a resiliência. |
| **Amazon CloudWatch Alarms / SNS** *(opcional)* | Alarme sobre CPU/erros da task notificando por SNS. | Camada de monitoramento proativo (pilar de observabilidade da disciplina). |

> Para valer pontos, cada serviço precisa de **evidência objetiva** (print/console) e justificativa no README **e** no vídeo. Serviços apenas citados não contam.

---

## 12. Limitações e observações

- **Credenciais temporárias (AWS Academy):** expiram a cada sessão; reatualize os secrets antes de rodar o pipeline.
- **Deploy local** é usado **apenas** como validação auxiliar; a entrega final apresenta evidências objetivas de **EC2** e **ECS**, conforme exigido.
- **Node 10 / imagem base:** o `front-end` original usa `node:10-alpine`; o Dockerfile mantém essa base para garantir compatibilidade e reprodutibilidade do build.
- **Imagem de bootstrap:** o `aws-setup.sh` cria o service com a imagem pública `weaveworksdemos/front-end:0.3.12` só no primeiro boot; a partir do primeiro push, o pipeline passa a entregar a imagem construída por você.

---

## 13. Referências

- Sock Shop — *Microservices Demo*: https://github.com/microservices-demo/microservices-demo
- Front-end (microsserviço): https://github.com/microservices-demo/front-end
- GitHub Actions — documentação: https://docs.github.com/actions
- Amazon ECS / Fargate: https://docs.aws.amazon.com/ecs/
- Amazon ECR: https://docs.aws.amazon.com/ecr/
- AWS Academy (LMS): cursos e laboratórios consultados (ver seção 4)
