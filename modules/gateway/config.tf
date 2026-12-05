locals {
  config_mount_path = "/etc/litellm"
  config_file       = "config.yaml"
  # LiteLLM loads the policy hook from the directory that holds config.yaml.
  policy_hook_file = "gateway_policy.py"
  config_hash      = sha256("${var.litellm_config}\n${var.policy_hook}")
}

# Holds the two files the container mounts read-only. The policy hook is code
# the gateway executes, so write access to this bucket must stay as tight as
# access to the service itself.
resource "google_storage_bucket" "config" {
  project                     = var.project_id
  name                        = "${var.project_id}-${var.name}-config"
  location                    = var.region
  labels                      = var.labels
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = true

  versioning {
    enabled = true
  }

  dynamic "encryption" {
    for_each = var.kms_key_name == null ? [] : [1]
    content {
      default_kms_key_name = var.kms_key_name
    }
  }
}

resource "google_storage_bucket_object" "config" {
  bucket       = google_storage_bucket.config.name
  name         = local.config_file
  content      = var.litellm_config
  content_type = "application/yaml"
}

resource "google_storage_bucket_object" "policy_hook" {
  bucket       = google_storage_bucket.config.name
  name         = local.policy_hook_file
  content      = var.policy_hook
  content_type = "text/x-python"
}

resource "google_storage_bucket_iam_member" "runtime" {
  bucket = google_storage_bucket.config.name
  role   = "roles/storage.objectViewer"
  member = var.runtime_member
}
