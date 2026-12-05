data "google_project" "this" {
  count      = var.grant_dlp_to_armor_sa ? 1 : 0
  project_id = var.project_id
}

locals {
  armor_service_agent = var.grant_dlp_to_armor_sa ? "serviceAccount:service-${data.google_project.this[0].number}@gcp-sa-modelarmor.iam.gserviceaccount.com" : null
}

# The runtime identity may call the sanitisation API; it cannot create or
# change templates.
resource "google_project_iam_member" "runtime_model_armor" {
  project = var.project_id
  role    = "roles/modelarmor.user"
  member  = var.runtime_member
}

# Redaction only: the Model Armor service agent reads and applies the
# Sensitive Data Protection templates.
resource "google_project_iam_member" "armor_dlp" {
  for_each = var.grant_dlp_to_armor_sa ? toset(["roles/dlp.user", "roles/dlp.reader"]) : toset([])

  project = var.project_id
  role    = each.value
  member  = local.armor_service_agent
}
