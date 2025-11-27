terraform {
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 5.0"
    }
  }
}

provider "google" {
  project = var.gcp_project_id
  region  = var.gcp_region
}

resource "google_storage_bucket" "ccr_pdfs" {
  name          = var.gcs_bucket_name
  location      = var.gcp_region
  force_destroy = true # Set to false for production environments

  uniform_bucket_level_access = true
}
