locals {
  create_template = var.create_template
  redact          = local.create_template && var.pii == "redact"
  template_id     = local.create_template ? google_model_armor_template.this[0].template_id : var.template_id

  rai_filter_types = ["HATE_SPEECH", "HARASSMENT", "SEXUALLY_EXPLICIT", "DANGEROUS"]
}

resource "google_model_armor_template" "this" {
  count = local.create_template ? 1 : 0

  project     = var.project_id
  location    = var.location
  template_id = var.template_id
  labels      = var.labels

  filter_config {
    dynamic "pi_and_jailbreak_filter_settings" {
      for_each = var.prompt_attacks ? [1] : []
      content {
        filter_enforcement = "ENABLED"
        confidence_level   = var.confidence_level
      }
    }

    dynamic "malicious_uri_filter_settings" {
      for_each = var.malicious_uri ? [1] : []
      content {
        filter_enforcement = "ENABLED"
      }
    }

    dynamic "rai_settings" {
      for_each = var.content_safety ? [1] : []
      content {
        dynamic "rai_filters" {
          for_each = local.rai_filter_types
          content {
            filter_type      = rai_filters.value
            confidence_level = var.confidence_level
          }
        }
      }
    }

    dynamic "sdp_settings" {
      for_each = var.pii == "off" ? [] : [1]
      content {
        dynamic "basic_config" {
          for_each = var.pii == "block" ? [1] : []
          content {
            filter_enforcement = "ENABLED"
          }
        }

        dynamic "advanced_config" {
          for_each = var.pii == "redact" ? [1] : []
          content {
            inspect_template    = google_data_loss_prevention_inspect_template.pii[0].id
            deidentify_template = google_data_loss_prevention_deidentify_template.pii[0].id
          }
        }
      }
    }
  }

  # The gateway calls the sanitisation API directly and blocks on its verdict,
  # so the template only needs to report findings.
  template_metadata {
    log_template_operations = false
    log_sanitize_operations = false
  }

  depends_on = [google_project_iam_member.armor_dlp]
}
