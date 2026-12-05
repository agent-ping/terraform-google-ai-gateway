variable "project_id" { type = string }
variable "region" { type = string }
variable "name" { type = string }
variable "labels" { type = map(string) }

variable "network" {
  description = "Network Cloud SQL takes its private address in."
  type        = string
}

variable "subnetwork" {
  description = "Subnetwork the migration job uses for Direct VPC egress."
  type        = string
}

variable "private_services_connection" {
  description = "ID of the private services connection, so the instance waits for it. Null when the caller manages it."
  type        = string
  default     = null
}

variable "tier" { type = string }
variable "disk_size_gb" { type = number }
variable "availability_type" { type = string }
variable "backup_retention_days" { type = number }
variable "point_in_time" { type = bool }
variable "deletion_protection" { type = bool }

variable "image" {
  description = "Digest-pinned LiteLLM image; the migration job runs the same image as the service."
  type        = string
}

variable "runtime_service_account" { type = string }
variable "runtime_member" { type = string }
variable "run_migrations_on_apply" { type = bool }
variable "credentials_version" { type = number }

variable "restrict_egress" {
  description = "Send all outbound traffic through the VPC instead of only private ranges."
  type        = bool
  default     = false
}

variable "kms_key_name" {
  description = "Customer-managed Cloud KMS key for data at rest, or null for Google-managed keys."
  type        = string
  default     = null
}
