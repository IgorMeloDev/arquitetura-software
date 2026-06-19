#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# Execução CONTROLADA do container front-end em uma instância Amazon EC2.
# Equivale ao que o pipeline (job deploy-ec2) faz via SSH — útil para rodar
# manualmente na instância durante a validação.
#
# Pré-requisitos NA INSTÂNCIA EC2:
#   - Docker instalado e em execução
#   - AWS CLI v2 instalada
#   - LabInstanceProfile anexado à instância (para puxar do ECR sem credenciais)
#   - Security Group liberando a porta 80 (HTTP)
#
# Uso:
#   ACCOUNT_ID=123456789012 IMAGE_TAG=latest ./deploy-ec2.sh
# ---------------------------------------------------------------------------
set -euo pipefail

AWS_REGION="${AWS_REGION:-us-east-1}"
ACCOUNT_ID="${ACCOUNT_ID:?Defina ACCOUNT_ID (ID da conta AWS)}"
ECR_REPOSITORY="${ECR_REPOSITORY:-sock-shop-front-end}"
IMAGE_TAG="${IMAGE_TAG:-latest}"

REGISTRY="${ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"
IMAGE="${REGISTRY}/${ECR_REPOSITORY}:${IMAGE_TAG}"

echo ">> [1/4] Login no Amazon ECR (via role da instância)"
aws ecr get-login-password --region "$AWS_REGION" \
  | docker login --username AWS --password-stdin "$REGISTRY"

echo ">> [2/4] Baixando a nova imagem: $IMAGE"
docker pull "$IMAGE"

echo ">> [3/4] Substituindo o container anterior pela nova versão"
docker rm -f front-end 2>/dev/null || true
docker run -d --name front-end -p 80:8079 --restart unless-stopped "$IMAGE"

echo ">> [4/4] Validação"
docker ps --filter "name=front-end"
sleep 5
if curl -fsS http://localhost/ -o /dev/null; then
  echo "OK - front-end respondeu HTTP 200 na porta 80 (execução controlada no EC2)"
else
  echo "ATENÇÃO - o container subiu, mas a porta 80 não respondeu ainda. Verifique: docker logs front-end"
fi
