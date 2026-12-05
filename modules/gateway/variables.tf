variable "project_id" { type = string }
variable "region" { type = string }
variable "name" { type = string }
variable "labels" { type = map(string) }

variable "image" {
  description = "Digest-pinned LiteLLM image."
  type        = string
}

variable "cpu" { type = string }
variable "memory" { type = string }
variable "min_instances" { type = number }
variable "max_instances" { type = number }
variable "concurrency" { type = number }
variable "request_timeout_seconds" { type = number }
variable "ui_enabled" { type = bool }

variable "runtime_service_account" { type = string }
variable "runtime_member" { type = string }

variable "behind_load_balancer" {
  description = "True restricts ingress to the load balancer and disables the default Cloud Run URL."
  type        = bool
}

variable "attach_vpc" { type = bool }

variable "network" {
  type    = string
  default = null
}

variable "subnetwork" {
  type    = string
  default = null
}

variable "litellm_config" {
  description = "Rendered LiteLLM config.yaml. Contains environment references only."
  type        = string
}

variable "policy_hook" {
  description = "Source of the gateway policy guardrail, stored next to config.yaml."
  type        = string
}

variable "database" {
  description = "Module-managed database connection details, or null."
  type = object({
    host            = string
    name            = string
    user            = string
    password_secret = string
    migration_run   = string
  })
  default = null
}

variable "existing_database_url_secret" {
  description = "Secret ID holding a full DATABASE_URL for a caller-managed database."
  type        = string
  default     = null
}

variable "master_key_secret" {
  description = "Existing secret ID for the LiteLLM master key; null creates one."
  type        = string
  default     = null
}

variable "salt_key_secret" {
  description = "Existing secret ID for the LiteLLM salt key; null creates one when a database is used."
  type        = string
  default     = null
}

variable "license_secret" {
  description = "Existing secret ID holding a LiteLLM Enterprise licence, or null for the OSS edition."
  type        = string
  default     = null
}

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

variable "guardrail_private_endpoint" {
  description = "Internal address of the private Model Armor endpoint, or null. Only used to roll a revision when it changes."
  type        = string
  default     = null
}
