output "alert_policy_ids" {
  description = "Alert policies created for the gateway."
  value = concat(
    google_monitoring_alert_policy.server_errors[*].id,
    google_monitoring_alert_policy.saturation[*].id,
    google_monitoring_alert_policy.guardrail_errors[*].id,
  )
}

output "dashboard_id" {
  value = var.create_dashboard ? google_monitoring_dashboard.this[0].id : null
}

output "log_metric_names" {
  value = [for m in google_logging_metric.this : m.name]
}
