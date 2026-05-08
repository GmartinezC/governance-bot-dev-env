#!/bin/bash
# setup.sh — Setup completo del ambiente de pruebas
# Uso: ./scripts/setup.sh MI_PROYECTO_ID us-central1

set -e

PROJECT_ID="${1:?Uso: $0 PROJECT_ID [REGION]}"
REGION="${2:-us-central1}"
TFSTATE_BUCKET="${PROJECT_ID}-tfstate"

echo "🚀 Setup governance-bot-dev-env"
echo "   Proyecto: ${PROJECT_ID}"
echo "   Región:   ${REGION}"
echo ""

# 1. Crear bucket para tfstate si no existe
echo "📦 Creando bucket para Terraform state..."
gsutil ls -b "gs://${TFSTATE_BUCKET}" 2>/dev/null || \
  gsutil mb -p "${PROJECT_ID}" -l "${REGION}" "gs://${TFSTATE_BUCKET}"

# 2. Terraform init + apply
echo ""
echo "🏗️  Desplegando infraestructura con Terraform..."
cd "$(dirname "$0")/../terraform"

terraform init \
  -backend-config="bucket=${TFSTATE_BUCKET}" \
  -backend-config="prefix=terraform/governance-bot-dev" \
  -input=false

terraform apply \
  -var="project_id=${PROJECT_ID}" \
  -var="region=${REGION}" \
  -var="environment=dev" \
  -auto-approve

# 3. Exportar .env para el agente
echo ""
echo "📝 Generando .env para el agente..."
terraform output -raw env_file_content > ../../proyecto-harness/.env
echo "   .env escrito en proyecto-harness/.env"

# 4. Seed de datos sintéticos
echo ""
echo "🌱 Cargando datos sintéticos de prueba..."
cd "../scripts"
pip install -q -r requirements.txt
python3 seed_data.py --project "${PROJECT_ID}" --region "${REGION}"

echo ""
echo "✅ Setup completo. Para correr el bot:"
echo "   cd ../../proyecto-harness"
echo "   pip install -r requirements.txt"
echo "   python -m agent.main"
