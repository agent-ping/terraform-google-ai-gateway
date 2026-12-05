output "template_id" {
  description = "Short ID of the Model Armor template the gateway calls."
  value       = local.template_id
}

output "template_name" {
  description = "Full resource name of the template."
  value       = "projects/${var.project_id}/locations/${var.location}/templates/${local.template_id}"
}

output "created" {
  description = "True when this module created the template."
  value       = local.create_template
}

output "dlp_template_names" {
  description = "Display names of the Sensitive Data Protection templates created for redaction."
  value = concat(
    google_data_loss_prevention_inspect_template.pii[*].display_name,
    google_data_loss_prevention_deidentify_template.pii[*].display_name,
  )
}
