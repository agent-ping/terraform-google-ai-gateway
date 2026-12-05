locals {
  service_filter = "resource.type=\"cloud_run_revision\" AND resource.labels.service_name=\"${var.service_name}\""

  # Counters only: no labels are extracted, so no request content, key or
  # matched text can end up in a metric.
  log_metrics = var.guardrails_enabled ? {
    guardrail_blocks = {
      description = "Requests or responses blocked by Model Armor."
      filter      = "${local.service_filter} AND (\"Content blocked by Model Armor\" OR \"Response blocked by Model Armor\")"
    }
    guardrail_errors = {
      description = "Model Armor calls that failed; with fail-closed enforcement each one is a denied request."
      filter      = "${local.service_filter} AND (\"Model Armor API error\" OR \"Model Armor pre-call error\")"
    }
  } : {}
}

resource "google_logging_metric" "this" {
  for_each = local.log_metrics

  project     = var.project_id
  name        = "${var.name}/${each.key}"
  description = each.value.description
  filter      = each.value.filter

  metric_descriptor {
    metric_kind = "DELTA"
    value_type  = "INT64"
    unit        = "1"
  }
}
