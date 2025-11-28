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

data "google_project" "project" {
}

resource "google_project_service" "apis" {
  for_each = toset([
    "cloudfunctions.googleapis.com",
    "cloudbuild.googleapis.com", # Required by Cloud Functions & Artifact Registry
    "run.googleapis.com",        # Required by Cloud Functions v2
    "artifactregistry.googleapis.com",
    "iam.googleapis.com",
    "eventarc.googleapis.com",   # Required for event triggers
    "pubsub.googleapis.com",     # Used by Eventarc for event routing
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

# Grant the Eventarc service account the necessary permissions to manage triggers.
# This is required for the event_trigger block in the function resource.
resource "google_project_iam_member" "eventarc_service_agent" {
  project = var.gcp_project_id
  role    = "roles/eventarc.serviceAgent"
  member  = "serviceAccount:service-${data.google_project.project.number}@gcp-sa-eventarc.iam.gserviceaccount.com"
}

# Grant the Cloud Storage service agent permission to publish to Pub/Sub topics.
# This is required by Eventarc to create a trigger for a GCS bucket.
resource "google_project_iam_member" "gcs_pubsub_publisher" {
  project = var.gcp_project_id
  role    = "roles/pubsub.publisher"
  member  = "serviceAccount:service-${data.google_project.project.number}@gs-project-accounts.iam.gserviceaccount.com"
  depends_on = [google_project_service.apis]
}

# Grant the service account permission to be invoked by Cloud Functions/Run.
# This allows the Eventarc trigger to start the function.
resource "google_project_iam_member" "function_invoker" {
  project = var.gcp_project_id
  role    = "roles/run.invoker"
  member  = "serviceAccount:${google_service_account.function_sa.email}"
}

# Grant the service account permission to receive Eventarc events.
resource "google_project_iam_member" "event_receiver" {
  project = var.gcp_project_id
  role    = "roles/eventarc.eventReceiver"
  member  = "serviceAccount:${google_service_account.function_sa.email}"
}

# Grant the service account permission to read objects from the PDF bucket.
resource "google_storage_bucket_iam_member" "pdf_reader" {
  bucket = google_storage_bucket.ccr_pdfs.name
  role   = "roles/storage.objectViewer"
  member = "serviceAccount:${google_service_account.function_sa.email}"
}

# Define the Cloud Function resource
resource "google_cloudfunctions2_function" "pdf_processor" {
  name     = "ccr-pdf-processor"
  location = var.gcp_region
  project  = var.gcp_project_id

  build_config {
    runtime     = "python311"
    entry_point = "process_ccr_pdf"
    # Tell Cloud Build where to find the source code.
    # Terraform will zip the specified directory and upload it.
    source {
      storage_source {
        # This is a temporary bucket Terraform uses for the source upload.
        # It is NOT your ccr_pdfs bucket.
        bucket = google_storage_bucket.ccr_pdfs.name
        object = google_storage_bucket_object.source_archive.name
      }
    }
  }

  service_config {
    max_instance_count    = 1
    min_instance_count    = 0
    available_memory      = "256Mi"
    timeout_seconds       = 60
    service_account_email = google_service_account.function_sa.email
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

  depends_on = [
    google_project_service.apis,
    google_artifact_registry_repository.docker_repo,
    google_project_iam_member.function_invoker,
    google_project_iam_member.event_receiver,
    google_storage_bucket_iam_member.pdf_reader,
    google_storage_bucket_object.source_archive,
    google_project_iam_member.eventarc_service_agent,
    google_project_iam_member.gcs_pubsub_publisher
  ]
}

# The source code for the function needs to be uploaded to GCS for Cloud Build to use.
data "archive_file" "function_source" {
  type        = "zip"
  source_dir  = "../functions"
  output_path = "/tmp/functions.zip"
}

resource "google_storage_bucket_object" "source_archive" {
  name   = "source.zip"
  bucket = google_storage_bucket.ccr_pdfs.name
  source = data.archive_file.function_source.output_path
}
