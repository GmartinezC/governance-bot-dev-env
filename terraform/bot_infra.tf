# ═══════════════════════════════════════════════════════════════
# APIs requeridas
# ═══════════════════════════════════════════════════════════════
locals {
  required_apis = [
    "bigquery.googleapis.com",
    "storage.googleapis.com",
    "firestore.googleapis.com",
    "pubsub.googleapis.com",
    "secretmanager.googleapis.com",
    "run.googleapis.com",
    "artifactregistry.googleapis.com",
    "cloudscheduler.googleapis.com",
    "iam.googleapis.com",
    "cloudasset.googleapis.com",
    "dlp.googleapis.com",
    "datacatalog.googleapis.com",
    "datalineage.googleapis.com",
    "securitycenter.googleapis.com",
    "cloudkms.googleapis.com",
    "orgpolicy.googleapis.com",
    "monitoring.googleapis.com",
    "eventarc.googleapis.com",
    "cloudbuild.googleapis.com",
    "vertexai.googleapis.com",
  ]
}

resource "google_project_service" "apis" {
  for_each           = toset(local.required_apis)
  project            = var.project_id
  service            = each.value
  disable_on_destroy = false
}

# ═══════════════════════════════════════════════════════════════
# GCS Bucket — reportes del bot  (GCS_REPORTS_BUCKET)
# ═══════════════════════════════════════════════════════════════
resource "google_storage_bucket" "reports" {
  project       = var.project_id
  name          = "${var.project_id}-governance-reports"
  location      = var.region
  force_destroy = false

  uniform_bucket_level_access = true
  versioning { enabled = true }

  lifecycle_rule {
    condition { age = 90 }
    action {
      type          = "SetStorageClass"
      storage_class = "NEARLINE"
    }
  }

  labels = {
    env        = var.environment
    managed_by = "terraform"
    purpose    = "governance-reports"
  }

  depends_on = [google_project_service.apis]
}

# ═══════════════════════════════════════════════════════════════
# Firestore — state store del agente  (FIRESTORE_DATABASE)
# ═══════════════════════════════════════════════════════════════
resource "google_firestore_database" "default" {
  project     = var.project_id
  name        = "(default)"
  location_id = var.region
  type        = "FIRESTORE_NATIVE"

  depends_on = [google_project_service.apis]
}

# ═══════════════════════════════════════════════════════════════
# BigQuery — resultados y findings  (BQ_DATASET)
# ═══════════════════════════════════════════════════════════════
resource "google_bigquery_dataset" "governance" {
  project     = var.project_id
  dataset_id  = "governance_bot"
  location    = var.region
  description = "Resultados y findings del bot de gobierno de datos"

  labels = {
    env        = var.environment
    managed_by = "terraform"
  }

  depends_on = [google_project_service.apis]
}

resource "google_bigquery_table" "governance_runs" {
  project             = var.project_id
  dataset_id          = google_bigquery_dataset.governance.dataset_id
  table_id            = "governance_runs"
  deletion_protection = false

  time_partitioning {
    type  = "DAY"
    field = "run_date"
  }

  schema = jsonencode([
    { name = "run_id",            type = "STRING",    mode = "REQUIRED" },
    { name = "project_id",        type = "STRING",    mode = "REQUIRED" },
    { name = "run_date",          type = "DATE",      mode = "REQUIRED" },
    { name = "started_at",        type = "TIMESTAMP", mode = "NULLABLE" },
    { name = "finished_at",       type = "TIMESTAMP", mode = "NULLABLE" },
    { name = "score_iam",         type = "FLOAT64",   mode = "NULLABLE" },
    { name = "score_dlp",         type = "FLOAT64",   mode = "NULLABLE" },
    { name = "score_catalog",     type = "FLOAT64",   mode = "NULLABLE" },
    { name = "score_lineage",     type = "FLOAT64",   mode = "NULLABLE" },
    { name = "score_policy",      type = "FLOAT64",   mode = "NULLABLE" },
    { name = "score_bq",          type = "FLOAT64",   mode = "NULLABLE" },
    { name = "score_scc",         type = "FLOAT64",   mode = "NULLABLE" },
    { name = "score_kms",         type = "FLOAT64",   mode = "NULLABLE" },
    { name = "score_overall",     type = "FLOAT64",   mode = "NULLABLE" },
    { name = "findings_count",    type = "INT64",     mode = "NULLABLE" },
    { name = "findings_critical", type = "INT64",     mode = "NULLABLE" },
    { name = "findings_high",     type = "INT64",     mode = "NULLABLE" },
    { name = "report_gcs_path",   type = "STRING",    mode = "NULLABLE" },
    { name = "status",            type = "STRING",    mode = "NULLABLE" },
  ])
}

resource "google_bigquery_table" "findings" {
  project             = var.project_id
  dataset_id          = google_bigquery_dataset.governance.dataset_id
  table_id            = "findings"
  deletion_protection = false

  time_partitioning {
    type  = "DAY"
    field = "detected_at"
  }

  schema = jsonencode([
    { name = "finding_id",     type = "STRING",    mode = "REQUIRED" },
    { name = "run_id",         type = "STRING",    mode = "REQUIRED" },
    { name = "project_id",     type = "STRING",    mode = "REQUIRED" },
    { name = "domain",         type = "STRING",    mode = "REQUIRED" },
    { name = "severity",       type = "STRING",    mode = "REQUIRED" },
    { name = "title",          type = "STRING",    mode = "NULLABLE" },
    { name = "description",    type = "STRING",    mode = "NULLABLE" },
    { name = "resource",       type = "STRING",    mode = "NULLABLE" },
    { name = "recommendation", type = "STRING",    mode = "NULLABLE" },
    { name = "detected_at",    type = "TIMESTAMP", mode = "REQUIRED" },
    { name = "status",         type = "STRING",    mode = "NULLABLE" },
  ])
}

# ═══════════════════════════════════════════════════════════════
# Pub/Sub — alertas  (PUBSUB_TOPIC_ALERTS)
# ═══════════════════════════════════════════════════════════════
resource "google_pubsub_topic" "alerts" {
  project = var.project_id
  name    = "governance-alerts"
  labels  = { env = var.environment, managed_by = "terraform" }

  depends_on = [google_project_service.apis]
}

resource "google_pubsub_subscription" "alerts_sub" {
  project = var.project_id
  name    = "governance-alerts-sub"
  topic   = google_pubsub_topic.alerts.name

  ack_deadline_seconds       = 60
  message_retention_duration = "604800s"
}

# ═══════════════════════════════════════════════════════════════
# Artifact Registry — imágenes Docker del bot
# ═══════════════════════════════════════════════════════════════
resource "google_artifact_registry_repository" "bot" {
  project       = var.project_id
  location      = var.region
  repository_id = "governance-bot"
  format        = "DOCKER"
  description   = "Imágenes del bot de gobierno de datos"

  depends_on = [google_project_service.apis]
}

# ═══════════════════════════════════════════════════════════════
# Service Account del bot + roles
# ═══════════════════════════════════════════════════════════════
resource "google_service_account" "bot_sa" {
  project      = var.project_id
  account_id   = "governance-bot-sa"
  display_name = "Governance Bot SA"
  description  = "Service account del bot de gobierno de datos (mínimo privilegio)"
}

locals {
  bot_roles = [
    "roles/cloudasset.viewer",
    "roles/dlp.reader",
    "roles/datacatalog.viewer",
    "roles/iam.securityReviewer",
    "roles/securitycenter.findingsViewer",
    "roles/bigquery.dataViewer",
    "roles/bigquery.jobUser",
    "roles/cloudkms.viewer",
    "roles/orgpolicy.policyViewer",
    "roles/datalineage.viewer",
    "roles/storage.objectCreator",
    "roles/pubsub.publisher",
    "roles/datastore.user",
    "roles/secretmanager.secretAccessor",
    "roles/run.invoker",
  ]
}

resource "google_project_iam_member" "bot_roles" {
  for_each = toset(local.bot_roles)
  project  = var.project_id
  role     = each.value
  member   = "serviceAccount:${google_service_account.bot_sa.email}"
}

# ═══════════════════════════════════════════════════════════════
# Secret Manager — config del bot
# ═══════════════════════════════════════════════════════════════
resource "google_secret_manager_secret" "bot_config" {
  project   = var.project_id
  secret_id = "governance-bot-config"

  replication {
    auto {}
  }

  depends_on = [google_project_service.apis]
}

resource "google_secret_manager_secret_version" "bot_config" {
  secret = google_secret_manager_secret.bot_config.id
  secret_data = jsonencode({
    GCP_PROJECT_ID      = var.project_id
    GCP_REGION          = var.region
    BQ_DATASET          = "governance_bot"
    GCS_REPORTS_BUCKET  = google_storage_bucket.reports.name
    PUBSUB_TOPIC_ALERTS = google_pubsub_topic.alerts.name
    VERTEX_MODEL        = "gemini-1.5-pro"
    LOG_LEVEL           = "INFO"
    TARGET_PROJECTS     = join(",", length(var.target_projects) > 0 ? var.target_projects : [var.project_id])
    AUDIT_SCOPE         = "iam,dlp,catalog,lineage,policy,bq,scc,kms"
  })
}
