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

resource "google_project_service" "apis" {
  for_each = toset([
    "cloudfunctions.googleapis.com",
    "cloudbuild.googleapis.com", # Required by Cloud Functions & Artifact Registry
    "run.googleapis.com",        # Required by Cloud Functions v2
    "artifactregistry.googleapis.com",
    "iam.googleapis.com",
  ])
  project            = var.gcp_project_id
  service            = each.key
  disable_on_destroy = false
}

resource "google_storage_bucket" "ccr_pdfs" {
  name          = var.gcs_bucket_name
  location      = var.gcp_region
  force_destroy = true # Set to false for production environments

  uniform_bucket_level_access = true
  depends_on = [google_project_service.apis]
}

resource "google_artifact_registry_repository" "docker_repo" {
  location      = var.gcp_region
  repository_id = var.artifact_registry_repo_name
  description   = "Docker repository for CC&R Agent functions"
  format        = "DOCKER"
  project       = var.gcp_project_id

  depends_on = [google_project_service.apis]
}

# Create a dedicated service account for the function
resource "google_service_account" "function_sa" {
  account_id   = "ccr-function-sa"
  display_name = "CC&R Processing Function Service Account"
  project      = var.gcp_project_id
}

# Define the Cloud Function resource
resource "google_cloudfunctions2_function" "pdf_processor" {
  name     = "ccr-pdf-processor"
  location = var.gcp_region
  project  = var.gcp_project_id

  build_config {
    runtime     = "python311"
    entry_point = "process_ccr_pdf"
    # This block is now empty because we are not building from source.
    # Instead, we specify the pre-built image in the service_config.
  }

  service_config {
    max_instance_count    = 1
    min_instance_count    = 0
    available_memory      = "256Mi"
    timeout_seconds       = 60
    service_account_email = google_service_account.function_sa.email
    # This tells the function which Docker image to run.
    # NOTE: You must build and push an image with this name and tag first!
    docker_repository = google_artifact_registry_repository.docker_repo.id
    docker_image      = "${var.gcp_region}-docker.pkg.dev/${var.gcp_project_id}/${google_artifact_registry_repository.docker_repo.repository_id}/ccr-pdf-processor:latest"
  }

  event_trigger {
    trigger_region        = var.gcp_region
    event_type            = "google.cloud.storage.object.v1.finalized"
    retry_policy          = "RETRY_POLICY_RETRY"
    service_account_email = google_service_account.function_sa.email
    event_filters {
      attribute = "bucket"
      value     = google_storage_bucket.ccr_pdfs.name
    }
  }

  depends_on = [google_project_service.apis, google_artifact_registry_repository.docker_repo]
}
