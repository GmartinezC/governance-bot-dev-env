variable "project_id" {
  description = "GCP project ID donde se despliega todo"
  type        = string
}

variable "region" {
  description = "Región GCP"
  type        = string
  default     = "us-central1"
}

variable "environment" {
  description = "Ambiente: dev | staging | prod"
  type        = string
  default     = "dev"
}

variable "target_projects" {
  description = "Proyectos GCP que auditará el bot (puede ser el mismo project_id en dev)"
  type        = list(string)
  default     = []
}

variable "alert_email" {
  description = "Email para recibir alertas del bot"
  type        = string
  default     = ""
}
