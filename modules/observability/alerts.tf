locals {
  run_filter = "resource.type = \"cloud_run_revision\" AND resource.labels.service_name = \"${var.service_name}\""
}

resource "google_monitoring_alert_policy" "server_errors" {
  count = var.create_alerts ? 1 : 0

  project               = var.project_id
  display_name          = "${var.name}: gateway 5xx responses"
  combiner              = "OR"
  notification_channels = var.notification_channels

  conditions {
    display_name = "5xx responses above 1 per second for 5 minutes"
    condition_threshold {
      filter          = "${local.run_filter} AND metric.type = \"run.googleapis.com/request_count\" AND metric.labels.response_code_class = \"5xx\""
      comparison      = "COMPARISON_GT"
      threshold_value = 1
      duration        = "300s"
      aggregations {
        alignment_period     = "60s"
        per_series_aligner   = "ALIGN_RATE"
        cross_series_reducer = "REDUCE_SUM"
      }
      trigger {
        count = 1
      }
    }
  }

  documentation {
    mime_type = "text/markdown"
    content   = "The AI gateway is returning server errors. Check Cloud Run logs for upstream model errors, database connectivity and guardrail failures. See docs/operations.md."
  }
}

resource "google_monitoring_alert_policy" "saturation" {
  count = var.create_alerts ? 1 : 0

  project               = var.project_id
  display_name          = "${var.name}: gateway at maximum instances"
  combiner              = "OR"
  notification_channels = var.notification_channels

  conditions {
    display_name = "Instance count at the configured maximum for 10 minutes"
    condition_threshold {
      filter          = "${local.run_filter} AND metric.type = \"run.googleapis.com/container/instance_count\""
      comparison      = "COMPARISON_GT"
      threshold_value = var.max_instances - 0.5
      duration        = "600s"
      aggregations {
        alignment_period     = "60s"
        per_series_aligner   = "ALIGN_MAX"
        cross_series_reducer = "REDUCE_SUM"
      }
      trigger {
        count = 1
      }
    }
  }

  documentation {
    mime_type = "text/markdown"
    content   = "The AI gateway has been running at runtime.max_instances. Requests may queue or fail. Review load, then raise the limit deliberately: it is also a cost bound."
  }
}

resource "google_monitoring_alert_policy" "guardrail_errors" {
  count = var.create_alerts && var.guardrails_enabled ? 1 : 0

  project               = var.project_id
  display_name          = "${var.name}: guardrail calls failing"
  combiner              = "OR"
  notification_channels = var.notification_channels

  conditions {
    display_name = "Model Armor errors logged for 5 minutes"
    condition_threshold {
      filter          = "resource.type = \"cloud_run_revision\" AND metric.type = \"logging.googleapis.com/user/${google_logging_metric.this["guardrail_errors"].name}\""
      comparison      = "COMPARISON_GT"
      threshold_value = 0
      duration        = "300s"
      aggregations {
        alignment_period     = "60s"
        per_series_aligner   = "ALIGN_RATE"
        cross_series_reducer = "REDUCE_SUM"
      }
      trigger {
        count = 1
      }
    }
  }

  documentation {
    mime_type = "text/markdown"
    content   = "Model Armor calls are failing. Enforcement is fail-closed, so affected requests are being denied. Check Model Armor quota, the runtime identity's roles/modelarmor.user grant and the template location."
  }
}
