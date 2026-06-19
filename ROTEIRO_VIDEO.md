# Roteiro do vídeo — Pipeline CI/CD do Sock Shop (EC2 + ECS)

**Aluno:** Breno da Silva Rodrigues
**Duração sugerida:** 6 a 9 minutos
**Objetivo:** demonstrar o pipeline funcionando, a aplicação da arquitetura em **EC2** e **ECS**, e explicar tecnicamente as decisões. (Critério: 30% da nota.)

> Dica: grave a tela em 1080p, com áudio narrando. Tenha as abas já abertas: GitHub (repo + Actions), Console AWS (ECR, ECS, EC2, CloudWatch) e a aplicação no navegador. Mantenha o ritmo — mostre, não fique só falando.

---

## Bloco 0 — Abertura (≈ 30s)
**Fala:** "Olá, sou o Breno. Este vídeo demonstra a Parte 3 do projeto Sock Shop: um pipeline CI/CD para o microsserviço front-end, usando GitHub Actions, Docker, Amazon ECR, EC2 e ECS Fargate."
**Tela:** README aberto no título e no diagrama de arquitetura.

## Bloco 1 — Arquitetura e decisões (≈ 1min)
**Fala:** explique o diagrama: CI faz testes, build e push da imagem para o ECR; o CD entrega a MESMA imagem em dois lugares — EC2 como **execução controlada/validação** e ECS Fargate como **produção orquestrada**. Cite os limites de cada um (EC2 = host único, sem orquestração; ECS = orquestra, escala e cura sozinho) e por que se complementam.
**Tela:** seções 2 e 3 do README (diagrama + justificativa EC2/ECS).

## Bloco 2 — AWS Academy (≈ 30s)
**Fala:** "Como pré-requisito, utilizei os recursos do AWS Academy sobre EC2, contêineres, ECS e CI/CD." Cite 2–3 cursos/labs reais que você acessou.
**Tela:** seção 4 do README (tabela preenchida) e, se possível, o LMS aberto.

## Bloco 3 — Código do pipeline (≈ 1min)
**Fala:** percorra o `ci-cd.yml`: jobs `test` → `build-and-push` → `deploy-ec2` / `deploy-ecs`. Aponte: testes mocha, build/push para o ECR com tag do commit (`:sha`), e os dois deploys. Mostre rapidamente o `Dockerfile` (porta 8079) e a `task-definition.json` (Fargate, awslogs).
**Tela:** arquivos `ci-cd.yml`, `Dockerfile`, `ecs/task-definition.json`.

## Bloco 4 — Disparando o pipeline (≈ 1min) — **a parte mais importante**
**Fala:** "Vou alterar algo visível no front-end para provar a entrega da nova versão." Faça uma mudança simples (ex.: texto do rodapé/título), `git commit` e `git push`.
**Tela:** o `git push` no terminal e, em seguida, a aba **Actions** com o workflow iniciando.

## Bloco 5 — CI em ação (≈ 1min)
**Fala:** mostre o job `test` (testes passando) e o `build-and-push` (build da imagem e push). Em seguida, abra o **Amazon ECR** e mostre a nova imagem com a tag do commit.
**Tela:** logs dos jobs no Actions → console **ECR** com a imagem `:sha`.

## Bloco 6 — CD no EC2 / execução controlada (≈ 1min)
**Fala:** mostre o job `deploy-ec2` verde. Conecte por SSH (ou mostre já conectado) e rode `docker ps` para ver o container novo. Abra `http://<IP_EC2>/` no navegador.
**Tela:** log do job → terminal com `docker ps` → front-end no navegador (porta 80).

## Bloco 7 — CD no ECS / produção orquestrada (≈ 1min)
**Fala:** mostre o job `deploy-ecs` verde. No console **ECS**, mostre o service com a **nova revisão** da task definition, os eventos do *deployment* e a task `RUNNING`. Abra `http://<IP_FARGATE>:8079` e mostre a **mudança da nova versão** refletida (fechando o ciclo do CD).
**Tela:** console **ECS** (service → Deployments/Tasks/Events) → app no navegador com a alteração.

## Bloco 8 — Serviço extra / observabilidade (≈ 30s)
**Fala:** "Como serviço complementar, os logs do ECS vão para o CloudWatch." Mostre o log group `/ecs/sock-shop-front-end`. (Se tiver ALB, mostre aqui também.)
**Tela:** console **CloudWatch Logs** com o stream da aplicação.

## Bloco 9 — Encerramento (≈ 30s)
**Fala:** recapitule: "O pipeline automatiza testes, build e entrega da mesma imagem versionada em EC2 e ECS, de forma previsível e reprodutível." Agradeça.
**Tela:** volte ao diagrama do README.

---

## Checklist do que NÃO pode faltar no vídeo
- [ ] Explicação da relação **EC2 (validação)** × **ECS (produção)** com os limites de cada um.
- [ ] Pipeline disparado por um **push real** e rodando ao vivo.
- [ ] **CI:** testes + build + imagem no **ECR** (tag do commit).
- [ ] **CD EC2:** `docker ps` + app respondendo.
- [ ] **CD ECS:** nova revisão da task + task `RUNNING` + app respondendo.
- [ ] **Nova versão** visível depois do deploy (prova do CD ponta a ponta).
- [ ] Pelo menos **1 serviço extra** com evidência (CloudWatch Logs).
