variable "project_id" { type = string }
variable "region" { type = string }
variable "name" { type = string }

variable "attach_vpc" {
  description = "Whether the gateway needs a VPC (false for stateless deployments)."
  type        = bool
}

variable "create_network" { type = bool }

variable "network" {
  description = "Existing network self link, when create_network is false."
  type        = string
  default     = null
}

variable "subnetwork" {
  description = "Existing subnetwork self link, when create_network is false."
  type        = string
  default     = null
}

variable "subnet_cidr" { type = string }

variable "create_private_services_access" {
  description = "Reserve a range and peer with Google services so Cloud SQL can use a private IP."
  type        = bool
}

variable "create_load_balancer" { type = bool }

variable "domain" {
  type    = string
  default = null
}

variable "admin_domain" {
  type    = string
  default = null
}

variable "allowed_source_ranges" { type = list(string) }
variable "admin_source_ranges" { type = list(string) }

variable "admin_iap_members" {
  description = "IAM members allowed through Identity-Aware Proxy on the admin host. Empty leaves IAP off."
  type        = list(string)
  default     = []
}
variable "rate_limit_per_minute" { type = number }

variable "inference_paths" {
  description = "Exact request paths allowed on the inference host."
  type        = list(string)

  validation {
    condition     = length(var.inference_paths) <= 5
    error_message = "At most five inference paths: a Cloud Armor expression holds five sub-expressions."
  }
}

variable "cloud_run_service" {
  description = "Name of the Cloud Run service the load balancer fronts."
  type        = string
}

variable "restrict_egress" {
  description = "Whether the gateway sends all outbound traffic through the VPC."
  type        = bool
  default     = false
}

variable "guardrail_location" {
  description = "Model Armor location the gateway calls, or null when guardrails are off."
  type        = string
  default     = null
}
