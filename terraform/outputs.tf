output "reports_bucket" {
  value       = google_storage_bucket.reports.name
  description = "GCS_REPORTS_BUCKET — usar en .env"
}

output "bq_dataset" {
  value       = google_bigquery_dataset.governance.dataset_id
  description = "BQ_DATASET — usar en .env"
}

output "pubsub_topic" {
  value       = google_pubsub_topic.alerts.name
  description = "PUBSUB_TOPIC_ALERTS — usar en .env"
}

output "bot_sa_email" {
  value       = google_service_account.bot_sa.email
  description = "Service Account del bot"
}

output "artifact_registry" {
  value       = "${var.region}-docker.pkg.dev/${var.project_id}/governance-bot"
  description = "URI del Artifact Registry para push de imagen"
}

output "env_file_content" {
  description = "Contenido listo para copiar en el .env del agente"
  value       = <<-EOT
    GCP_PROJECT_ID=${var.project_id}
    GCP_REGION=${var.region}
    FIRESTORE_DATABASE=(default)
    BQ_DATASET=${google_bigquery_dataset.governance.dataset_id}
    GCS_REPORTS_BUCKET=${google_storage_bucket.reports.name}
    PUBSUB_TOPIC_ALERTS=${google_pubsub_topic.alerts.name}
    VERTEX_MODEL=gemini-1.5-pro
    LOG_LEVEL=INFO
    TARGET_PROJECTS=${var.project_id}
    AUDIT_SCOPE=iam,dlp,catalog,lineage,policy,bq,scc,kms
  EOT
}
