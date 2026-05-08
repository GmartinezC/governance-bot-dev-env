terraform {
  required_version = ">= 1.5"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 5.0"
    }
  }
  # terraform init -backend-config="bucket=TU_PROYECTO-tfstate"
  backend "gcs" {}
}

provider "google" {
  project = var.project_id
  region  = var.region
}
