# ═══════════════════════════════════════════════════════════════
# DATOS SINTÉTICOS DE PRUEBA — recursos con problemas de gobierno
# intencionales para que el bot los detecte como findings
# ═══════════════════════════════════════════════════════════════

# ── BQ Dataset sin labels ni descripción (finding: BQ) ─────────
resource "google_bigquery_dataset" "test_raw" {
  project    = var.project_id
  dataset_id = "test_data_raw"
  location   = var.region
  # SIN description — triggea finding BQ
  # SIN labels      — triggea finding BQ

  depends_on = [google_project_service.apis]
}

resource "google_bigquery_table" "test_transactions" {
  project             = var.project_id
  dataset_id          = google_bigquery_dataset.test_raw.dataset_id
  table_id            = "transactions"
  deletion_protection = false
  # SIN description — triggea finding BQ

  schema = jsonencode([
    { name = "transaction_id", type = "STRING",    mode = "REQUIRED" },
    { name = "user_id",        type = "STRING",    mode = "NULLABLE" },
    { name = "amount",         type = "FLOAT64",   mode = "NULLABLE" },
    { name = "currency",       type = "STRING",    mode = "NULLABLE" },
    { name = "created_at",     type = "TIMESTAMP", mode = "NULLABLE" },
    { name = "status",         type = "STRING",    mode = "NULLABLE" },
  ])
}

resource "google_bigquery_table" "test_users_pii" {
  project             = var.project_id
  dataset_id          = google_bigquery_dataset.test_raw.dataset_id
  table_id            = "users_pii"
  deletion_protection = false
  # SIN description + contiene PII — triggea findings BQ y DLP

  schema = jsonencode([
    { name = "user_id",       type = "STRING",  mode = "REQUIRED" },
    { name = "full_name",     type = "STRING",  mode = "NULLABLE" },
    { name = "email",         type = "STRING",  mode = "NULLABLE" },
    { name = "phone",         type = "STRING",  mode = "NULLABLE" },
    { name = "rut",           type = "STRING",  mode = "NULLABLE" },
    { name = "birth_date",    type = "DATE",    mode = "NULLABLE" },
    { name = "address",       type = "STRING",  mode = "NULLABLE" },
    { name = "credit_card",   type = "STRING",  mode = "NULLABLE" },
  ])
}

# ── BQ Dataset customer_data sin labels (finding: BQ) ──────────
resource "google_bigquery_dataset" "test_customer" {
  project    = var.project_id
  dataset_id = "customer_data"
  location   = var.region
  # SIN labels, SIN descripción

  depends_on = [google_project_service.apis]
}

resource "google_bigquery_table" "test_orders" {
  project             = var.project_id
  dataset_id          = google_bigquery_dataset.test_customer.dataset_id
  table_id            = "orders"
  deletion_protection = false

  schema = jsonencode([
    { name = "order_id",    type = "STRING",    mode = "REQUIRED" },
    { name = "customer_id", type = "STRING",    mode = "NULLABLE" },
    { name = "total",       type = "FLOAT64",   mode = "NULLABLE" },
    { name = "ordered_at",  type = "TIMESTAMP", mode = "NULLABLE" },
    { name = "shipped_at",  type = "TIMESTAMP", mode = "NULLABLE" },
    { name = "status",      type = "STRING",    mode = "NULLABLE" },
  ])
}

resource "google_bigquery_table" "test_payments" {
  project             = var.project_id
  dataset_id          = google_bigquery_dataset.test_customer.dataset_id
  table_id            = "payments"
  deletion_protection = false

  schema = jsonencode([
    { name = "payment_id",   type = "STRING",    mode = "REQUIRED" },
    { name = "order_id",     type = "STRING",    mode = "NULLABLE" },
    { name = "method",       type = "STRING",    mode = "NULLABLE" },
    { name = "card_number",  type = "STRING",    mode = "NULLABLE" },
    { name = "amount",       type = "FLOAT64",   mode = "NULLABLE" },
    { name = "processed_at", type = "TIMESTAMP", mode = "NULLABLE" },
  ])
}

# ── GCS bucket sin CMEK y sin uniform access (finding: KMS) ────
resource "google_storage_bucket" "test_landing" {
  project       = var.project_id
  name          = "${var.project_id}-test-landing"
  location      = var.region
  force_destroy = true
  # SIN default_kms_key_name — triggea finding KMS
  # SIN uniform_bucket_level_access — triggea finding Policy
}

resource "google_storage_bucket" "test_exports" {
  project       = var.project_id
  name          = "${var.project_id}-test-exports"
  location      = var.region
  force_destroy = true
  # SIN CMEK — triggea finding KMS
}

# ── Service account de prueba con role primitivo (finding: IAM) ─
resource "google_service_account" "test_sa" {
  project      = var.project_id
  account_id   = "test-overprivileged-sa"
  display_name = "Test SA con privilegios excesivos (SOLO DEV)"
  description  = "SA de prueba — tiene roles primitivos para triggear findings IAM"
}

resource "google_project_iam_member" "test_sa_editor" {
  project = var.project_id
  role    = "roles/editor"    # ← primitive role intencional para triggear finding IAM
  member  = "serviceAccount:${google_service_account.test_sa.email}"
}

# ═══════════════════════════════════════════════════════════════
# Outputs de recursos de prueba
# ═══════════════════════════════════════════════════════════════
output "test_datasets" {
  value = [
    google_bigquery_dataset.test_raw.dataset_id,
    google_bigquery_dataset.test_customer.dataset_id,
  ]
}

output "test_buckets" {
  value = [
    google_storage_bucket.test_landing.name,
    google_storage_bucket.test_exports.name,
  ]
}

output "test_sa_email" {
  value = google_service_account.test_sa.email
}
