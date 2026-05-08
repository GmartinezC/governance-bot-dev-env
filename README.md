# governance-bot-dev-env

Ambiente de desarrollo y pruebas para el bot de gobierno de datos GCP.

Crea toda la infraestructura necesaria y datos sintéticos con problemas de
gobierno intencionales para validar que el bot detecta los findings correctamente.

---

## Qué crea

### Infraestructura real (Terraform)
| Recurso | Nombre | Para qué |
|---------|--------|----------|
| GCS Bucket | `{project}-governance-reports` | `GCS_REPORTS_BUCKET` |
| Firestore | `(default)` native | State store del bot |
| BQ Dataset | `governance_bot` | Resultados y findings |
| BQ Tables | `governance_runs`, `findings` | Schema listo |
| Pub/Sub | `governance-alerts` | `PUBSUB_TOPIC_ALERTS` |
| Artifact Registry | `governance-bot` | Push de imagen Docker |
| Service Account | `governance-bot-sa` | SA del bot con roles |
| Secret Manager | `governance-bot-config` | Config encriptada |
| APIs | 20 APIs habilitadas | Todas las necesarias |

### Datos sintéticos con problemas intencionales
| Recurso | Problema | Finding esperado |
|---------|----------|-----------------|
| `test_data_raw` (dataset) | Sin labels ni descripción | BQ: LOW |
| `test_data_raw.users_pii` | RUT, email, tarjetas, teléfono | DLP: HIGH |
| `test_data_raw.transactions` | Sin descripción | BQ: LOW |
| `customer_data` (dataset) | Sin labels | BQ: LOW |
| `customer_data.payments` | Números de tarjeta | DLP: HIGH |
| `{project}-test-landing` | Sin CMEK, sin uniform access | KMS: MEDIUM, Policy: MEDIUM |
| `{project}-test-exports` | Sin CMEK | KMS: MEDIUM |
| `test-overprivileged-sa` | `roles/editor` (primitive role) | IAM: HIGH |

---

## Setup rápido

```bash
# Un solo comando hace todo:
./scripts/setup.sh MI_PROYECTO_ID us-central1
```

Esto:
1. Crea bucket GCS para Terraform state
2. Corre `terraform apply` (toda la infra)
3. Genera el `.env` para el agente automáticamente
4. Corre el seed de datos sintéticos

---

## Setup manual paso a paso

```bash
# 1. Terraform
cd terraform/
terraform init \
  -backend-config="bucket=MI_PROYECTO-tfstate" \
  -backend-config="prefix=terraform/governance-bot-dev"

terraform apply \
  -var="project_id=MI_PROYECTO" \
  -var="region=us-central1" \
  -var="environment=dev"

# Ver el .env generado
terraform output env_file_content

# 2. Datos sintéticos
cd ../scripts/
pip install -r requirements.txt
python3 seed_data.py --project MI_PROYECTO --rows 500

# 3. Correr el bot (desde la carpeta del agente)
cd ../../proyecto-harness
cp ..governance-bot-dev-env/.env .env   # o pegar el output de terraform
python -m agent.main
```

---

## Findings esperados al correr el bot

Después del setup, el bot debería detectar al menos:

- 🔴 **IAM HIGH:** `test-overprivileged-sa` tiene `roles/editor`
- 🔴 **DLP HIGH:** Tablas `users_pii` y `payments` con datos sensibles
- 🟡 **KMS MEDIUM:** Buckets `test-landing` y `test-exports` sin CMEK
- 🟡 **BQ LOW/MEDIUM:** Datasets sin labels ni descripción
- 🟡 **Policy MEDIUM:** Bucket sin `uniformBucketLevelAccess`

---

## Estructura

```
governance-bot-dev-env/
├── terraform/
│   ├── main.tf          # Provider + backend
│   ├── variables.tf     # Variables de entrada
│   ├── bot_infra.tf     # Infraestructura del bot (del .env.example)
│   ├── test_data.tf     # Recursos sintéticos con problemas de gobierno
│   └── outputs.tf       # Outputs + contenido del .env
├── scripts/
│   ├── seed_data.py     # Genera datos sintéticos en BQ/Firestore/GCS
│   ├── requirements.txt
│   └── setup.sh         # Script de setup completo
└── README.md
```
