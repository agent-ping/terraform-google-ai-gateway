locals {
  gateway_url = local.use_load_balancer ? "https://${var.networking.domain}" : module.gateway.service_uri
  admin_base  = local.use_load_balancer ? (var.networking.admin_domain != null ? "https://${var.networking.admin_domain}" : null) : module.gateway.service_uri
}

output "gateway_url" {
  description = "Base URL of the gateway."
  value       = local.gateway_url
}

output "openai_base_url" {
  description = "Value for an OpenAI-compatible client's base URL."
  value       = "${local.gateway_url}/v1"
}

output "admin_url" {
  description = "LiteLLM admin UI. Null when the UI is disabled or, with the load balancer, when no admin_domain is set (the UI is then unreachable by design)."
  value       = var.runtime.ui_enabled && local.admin_base != null ? "${local.admin_base}/ui" : null
}

output "health_url" {
  description = "Unauthenticated liveness endpoint."
  value       = "${local.gateway_url}/health/liveliness"
}

output "load_balancer_ip" {
  description = "Address to point the domain's DNS records at, or null with direct ingress."
  value       = module.networking.load_balancer_ip
}

output "service_name" {
  description = "Cloud Run service name."
  value       = module.gateway.service_name
}

output "service_account_email" {
  description = "Runtime identity of the gateway and the migration job."
  value       = google_service_account.runtime.email
}

output "deployment_id" {
  description = "Stable identifier for this deployment."
  value       = "projects/${var.project_id}/locations/${var.region}/services/${module.gateway.service_name}"
}

output "database_instance" {
  description = "Cloud SQL instance name, or null when the module does not manage a database."
  value       = local.manage_database ? module.persistence[0].instance_name : null
}

output "migration_job_name" {
  description = "Cloud Run job that applies schema migrations, or null."
  value       = local.manage_database ? module.persistence[0].migration_job_name : null
}

output "migration_command" {
  description = "Command that runs the schema migration job, or null."
  value       = local.manage_database ? module.persistence[0].migration_command : null
}

output "master_key_secret_id" {
  description = "Secret Manager secret ID of the LiteLLM master key. A reference, never the value."
  value       = module.gateway.master_key_secret_id
}

output "salt_key_secret_id" {
  description = "Secret Manager secret ID of the LiteLLM salt key, or null without a database."
  value       = module.gateway.salt_key_secret_id
}

output "database_password_secret_id" {
  description = "Secret Manager secret ID of the database password, or null when the module does not manage a database."
  value       = local.manage_database ? module.persistence[0].database_password_secret_id : null
}

output "model_armor_template_id" {
  description = "Model Armor template the gateway enforces, or null when security is disabled."
  value       = var.security.enabled ? module.security[0].template_id : null
}

output "guardrail_coverage" {
  description = "What the deployed configuration is set up to enforce, and its documented limitations. Describes configuration, not test results."
  value = {
    enabled         = var.security.enabled
    endpoints       = var.security.enabled ? ["/v1/chat/completions"] : []
    input_checks    = var.security.enabled ? "pre_call" : "none"
    output_checks   = var.security.enabled ? "post_call" : "none"
    prompt_attacks  = var.security.enabled && var.security.prompt_attacks
    content_safety  = var.security.enabled && var.security.content_safety
    malicious_uri   = var.security.enabled && var.security.malicious_uri
    pii             = var.security.enabled ? var.security.pii : "off"
    failure_mode    = var.security.enabled ? "closed" : "none"
    streaming       = "deny"
    path_allowlist  = local.use_load_balancer ? local.inference_paths : []
    verified_status = "preview"
    limitations     = local.limitations
  }
}

output "rendered_litellm_config" {
  description = "The config.yaml the gateway runs with. Contains environment references only, no credential values."
  value       = local.litellm_config_yaml
}

output "enabled_integrations" {
  description = "Optional integrations and whether they are on."
  value = {
    agentping = var.agentping.enabled
  }
}

output "alert_policy_ids" {
  description = "Monitoring alert policies created by the module."
  value       = module.observability.alert_policy_ids
}

output "dashboard_id" {
  description = "Monitoring dashboard, or null."
  value       = module.observability.dashboard_id
}

output "image" {
  description = "Container image the gateway runs, after any mirroring."
  value       = local.image
}
