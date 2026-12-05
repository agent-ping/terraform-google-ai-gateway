output "service_name" {
  value = google_cloud_run_v2_service.gateway.name
}

output "service_uri" {
  description = "Cloud Run URL. Not reachable from the internet when the load balancer is used."
  value       = google_cloud_run_v2_service.gateway.uri
}

output "master_key_secret_id" {
  description = "Secret Manager secret ID of the master key (reference only)."
  value       = local.master_key_secret
}

output "salt_key_secret_id" {
  description = "Secret Manager secret ID of the salt key, or null without a database."
  value       = local.salt_key_secret
}

output "config_bucket" {
  value = google_storage_bucket.config.name
}

output "config_sha256" {
  value = local.config_hash
}

output "ingress" {
  description = "Cloud Run ingress setting in effect."
  value       = google_cloud_run_v2_service.gateway.ingress
}

output "default_uri_disabled" {
  description = "True when the run.app URL is switched off."
  value       = google_cloud_run_v2_service.gateway.default_uri_disabled
}

output "environment_names" {
  description = "Names of the environment variables set on the container (no values)."
  value       = sort(concat(keys(local.plain_env), keys(local.secret_env)))
}

output "vpc_egress" {
  description = "Cloud Run VPC egress setting, or null without a VPC attachment."
  value       = try(google_cloud_run_v2_service.gateway.template[0].vpc_access[0].egress, null)
}

output "config_bucket_kms_key" {
  description = "Customer-managed key that encrypts the configuration bucket, or null."
  value       = try(google_storage_bucket.config.encryption[0].default_kms_key_name, null)
}
