output "network" {
  description = "Network the gateway attaches to, or null when no VPC is used."
  value       = local.network

  # The gateway must not start before its private path to the guardrail exists.
  depends_on = [google_dns_record_set.guardrail]
}

output "subnetwork" {
  description = "Subnetwork used for Direct VPC egress, or null."
  value       = local.subnetwork
}

output "private_services_connection" {
  description = "ID of the private services connection; passed on so Cloud SQL waits for it."
  value       = local.create_psa ? google_service_networking_connection.private_services[0].id : null
}

output "load_balancer_ip" {
  description = "Public address to point DNS records at, or null with direct ingress."
  value       = var.create_load_balancer ? google_compute_global_address.lb[0].address : null
}

output "inference_security_policy_id" {
  value = var.create_load_balancer ? google_compute_security_policy.inference[0].id : null
}

output "admin_security_policy_id" {
  value = var.create_load_balancer && var.admin_domain != null ? google_compute_security_policy.admin[0].id : null
}

output "path_allowlist_expr" {
  description = "Expression the inference policy matches allowed paths against."
  value       = local.path_allowlist_expr
}

output "created_network" {
  description = "True when this module created the VPC."
  value       = local.create_vpc
}

output "admin_iap_enabled" {
  description = "True when Identity-Aware Proxy protects the admin host."
  value       = try(google_compute_backend_service.admin[0].iap[0].enabled, false)
}

output "guardrail_private_endpoint" {
  description = "Internal address of the private Model Armor endpoint, or null."
  value       = try(google_compute_address.guardrail_endpoint[0].address, null)

  # Known only once the endpoint and its DNS record exist.
  depends_on = [google_dns_record_set.guardrail]
}

output "guardrail_private_host" {
  description = "Regional Model Armor host served by the private endpoint, or null."
  value       = try(google_network_connectivity_regional_endpoint.guardrail[0].target_google_api, null)
}
