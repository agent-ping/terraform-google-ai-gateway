terraform {
  required_version = ">= 1.11.0"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = ">= 8.0.0, < 9.0.0"
    }
  }

  # Keep state in a bucket you own, with versioning and restricted access.
  # Pass the bucket at init time so no environment detail is committed:
  #   terraform init -backend-config="bucket=<your-state-bucket>" -backend-config="prefix=ai-gateway/<environment>"
  backend "gcs" {}
}

provider "google" {
  project = var.project_id
  region  = var.region
}
