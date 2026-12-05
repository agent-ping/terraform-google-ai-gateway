output "instance_name" {
  value = google_sql_database_instance.this.name
}

output "private_ip_address" {
  value = google_sql_database_instance.this.private_ip_address
}

output "database_name" {
  value = google_sql_database.litellm.name
}

output "database_user" {
  value = google_sql_user.litellm.name
}

output "database_password_secret_id" {
  description = "Secret Manager secret ID holding the database password (reference only)."
  value       = google_secret_manager_secret.database_password.secret_id

  # Consumers must not start until the password exists in both places.
  depends_on = [
    google_secret_manager_secret_version.database_password,
    google_sql_user.litellm,
    google_secret_manager_secret_iam_member.database_password,
  ]
}

output "migration_job_name" {
  value = google_cloud_run_v2_job.migrations.name
}

output "migration_command" {
  description = "Command that runs the schema migration job and waits for it."
  value       = local.migration_command
}

output "migration_run_id" {
  description = "Changes whenever the migration job has been executed by Terraform; the service waits on it."
  value       = var.run_migrations_on_apply ? terraform_data.run_migrations[0].id : "manual"
}

output "deletion_protection" {
  value = google_sql_database_instance.this.deletion_protection
}

output "point_in_time_recovery" {
  value = var.point_in_time
}

output "public_ip_enabled" {
  value = google_sql_database_instance.this.settings[0].ip_configuration[0].ipv4_enabled
}

output "encryption_key_name" {
  description = "Customer-managed key that encrypts the database, or null."
  value       = google_sql_database_instance.this.encryption_key_name
}
