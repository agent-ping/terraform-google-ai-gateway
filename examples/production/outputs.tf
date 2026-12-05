output "gateway_url" {
  description = "Base URL of the gateway."
  value       = module.ai_gateway.gateway_url
}

output "openai_base_url" {
  description = "Base URL for OpenAI-compatible clients."
  value       = module.ai_gateway.openai_base_url
}

output "admin_url" {
  description = "Admin UI URL, or null when it is not exposed."
  value       = module.ai_gateway.admin_url
}

output "load_balancer_ip" {
  description = "Address for DNS records, or null with direct ingress."
  value       = module.ai_gateway.load_balancer_ip
}

output "master_key_secret_id" {
  description = "Secret Manager ID of the master key (a reference, not the key)."
  value       = module.ai_gateway.master_key_secret_id
}

output "migration_command" {
  description = "Command that runs schema migrations."
  value       = module.ai_gateway.migration_command
}

output "guardrail_coverage" {
  description = "Configured guardrail coverage and limitations."
  value       = module.ai_gateway.guardrail_coverage
}
