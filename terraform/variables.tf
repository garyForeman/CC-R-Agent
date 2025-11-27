variable "gcp_project_id" {
  type        = string
  description = "The GCP project ID to deploy resources into."
}

variable "gcp_region" {
  type        = string
  description = "The GCP region to deploy resources into."
  default     = "us-central1"
}

variable "gcs_bucket_name" {
  type        = string
  description = "The name of the GCS bucket to store CC&R PDFs. Must be globally unique."
}

variable "artifact_registry_repo_name" {
  type        = string
  description = "The name of the Artifact Registry repository for Docker images."
  default     = "ccr-agent-repo"
}
