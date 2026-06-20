#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# Provisionamento ÚNICO da infraestrutura na AWS Academy (Learner Lab).
# Cria: repositório ECR, log group do CloudWatch, cluster ECS, task definition
# inicial (bootstrap com a imagem pública) e o serviço ECS Fargate.
#
# Rode na SUA máquina (com AWS CLI usando as credenciais temporárias do
# Learner Lab) OU no AWS CloudShell do laboratório.
# Edite SUBNET_ID e SECURITY_GROUP_ID antes de executar.
# ---------------------------------------------------------------------------
set -euo pipefail

# ===================== EDITE AQUI =====================
export AWS_REGION="us-east-1"
ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)"
SUBNET_ID="subnet-XXXXXXXX"          # uma subnet pública da sua VPC default
SECURITY_GROUP_ID="sg-XXXXXXXX"      # SG liberando as portas 80 e 8079 (TCP)
# =====================================================

ECR_REPOSITORY="sock-shop-front-end"
CLUSTER="sock-shop-cluster"
SERVICE="front-end-service"
FAMILY="sock-shop-front-end"
LOG_GROUP="/ecs/sock-shop-front-end"
BOOTSTRAP_IMAGE="weaveworksdemos/front-end:0.3.12"  # imagem pública só para o 1º boot
REGISTRY="${ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"

echo ">> Conta: $ACCOUNT_ID | Região: $AWS_REGION"

echo ">> [1/5] Criando repositório ECR (idempotente)"
aws ecr describe-repositories --repository-names "$ECR_REPOSITORY" >/dev/null 2>&1 \
  || aws ecr create-repository --repository-name "$ECR_REPOSITORY" >/dev/null
echo "    ECR: ${REGISTRY}/${ECR_REPOSITORY}"

echo ">> [2/5] Criando log group no CloudWatch (idempotente)"
aws logs create-log-group --log-group-name "$LOG_GROUP" 2>/dev/null || true

echo ">> [3/5] Criando cluster ECS (idempotente)"
aws ecs create-cluster --cluster-name "$CLUSTER" >/dev/null

echo ">> [4/5] Registrando task definition inicial (bootstrap)"
cat > /tmp/td-bootstrap.json <<JSON
{
  "family": "${FAMILY}",
  "networkMode": "awsvpc",
  "requiresCompatibilities": ["FARGATE"],
  "cpu": "256",
  "memory": "512",
  "executionRoleArn": "arn:aws:iam::${ACCOUNT_ID}:role/LabRole",
  "taskRoleArn": "arn:aws:iam::${ACCOUNT_ID}:role/LabRole",
  "containerDefinitions": [
    {
      "name": "front-end",
      "image": "${BOOTSTRAP_IMAGE}",
      "essential": true,
      "portMappings": [{ "containerPort": 8079, "protocol": "tcp" }],
      "logConfiguration": {
        "logDriver": "awslogs",
        "options": {
          "awslogs-group": "${LOG_GROUP}",
          "awslogs-region": "${AWS_REGION}",
          "awslogs-stream-prefix": "ecs",
          "awslogs-create-group": "true"
        }
      }
    }
  ]
}
JSON
aws ecs register-task-definition --cli-input-json file:///tmp/td-bootstrap.json >/dev/null

echo ">> [5/5] Criando serviço ECS Fargate com IP público"
aws ecs create-service \
  --cluster "$CLUSTER" \
  --service-name "$SERVICE" \
  --task-definition "$FAMILY" \
  --desired-count 1 \
  --launch-type FARGATE \
  --network-configuration "awsvpcConfiguration={subnets=[${SUBNET_ID}],securityGroups=[${SECURITY_GROUP_ID}],assignPublicIp=ENABLED}" \
  >/dev/null || echo "    (Serviço já existe ou ajuste subnet/SG e tente de novo.)"

echo ""
echo "==================================================================="
echo "Infra pronta. Agora:"
echo "  1) Anote o ACCOUNT_ID: ${ACCOUNT_ID}"
echo "  2) Cadastre os GitHub Secrets (ver README)."
echo "  3) Dê push na branch main para disparar o pipeline CI/CD."
echo "==================================================================="
