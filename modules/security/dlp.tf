# Sensitive Data Protection templates, created only for pii = "redact".
# Model Armor needs both an inspect and a de-identify template in its own
# location to return sanitised text instead of a bare finding.
resource "google_data_loss_prevention_inspect_template" "pii" {
  count = local.redact ? 1 : 0

  parent       = "projects/${var.project_id}/locations/${var.location}"
  display_name = "${var.name}-pii-inspect"
  description  = "Information types the AI gateway redacts."

  inspect_config {
    min_likelihood = "POSSIBLE"

    dynamic "info_types" {
      for_each = toset(var.pii_info_types)
      content {
        name = info_types.value
      }
    }
  }
}

resource "google_data_loss_prevention_deidentify_template" "pii" {
  count = local.redact ? 1 : 0

  parent       = "projects/${var.project_id}/locations/${var.location}"
  display_name = "${var.name}-pii-redact"
  description  = "Replaces each finding with its information type name."

  deidentify_config {
    info_type_transformations {
      transformations {
        primitive_transformation {
          replace_with_info_type_config = true
        }
      }
    }
  }
}
