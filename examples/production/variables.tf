variable "project_id" {
  description = "Google Cloud project to deploy into."
  type        = string
}

variable "region" {
  description = "Region for the gateway and its Model Armor template."
  type        = string
}

variable "name" {
  description = "Prefix for resource names. Change it to run more than one gateway in a project."
  type        = string
  default     = "ai-gateway"
}

variable "model_id" {
  description = "Vertex AI model ID your project has access to in this region."
  type        = string
}

variable "model_location" {
  description = "Vertex AI location that serves the model, when it differs from region. Some models are served only from \"global\". Null uses region."
  type        = string
  default     = null
}

variable "domain" {
  description = "Host name clients use, for example gateway.example.com. Point its DNS A record at the load_balancer_ip output."
  type        = string
}

variable "admin_domain" {
  description = "Separate host name for the admin UI and management API. Null leaves them unreachable from the internet."
  type        = string
  default     = null
}

variable "admin_source_ranges" {
  description = "CIDR ranges allowed to reach the admin host. Required with admin_domain."
  type        = list(string)
  default     = []
}

variable "admin_iap_members" {
  description = "IAM members allowed to sign in to the admin host through Identity-Aware Proxy, for example [\"group:platform-admins@example.com\"]. Empty leaves IAP off."
  type        = list(string)
  default     = []
}

variable "allowed_source_ranges" {
  description = "CIDR ranges allowed to call the inference API. Empty allows any source (still key-authenticated and rate limited)."
  type        = list(string)
  default     = []
}

variable "restrict_egress" {
  description = "Send all outbound traffic through the VPC, so the gateway can reach Google APIs and nothing else unless the network has a NAT gateway."
  type        = bool
  default     = false
}

variable "existing_network" {
  description = "Reuse an existing VPC: self links of the network and a /26-or-larger subnetwork in the region. Null creates a dedicated VPC. Set private_services_access to false if the VPC already peers with Google services."
  type = object({
    network                 = string
    subnetwork              = string
    private_services_access = optional(bool, true)
  })
  default = null
}

variable "notification_channels" {
  description = "Monitoring notification channel IDs for alerts."
  type        = list(string)
  default     = []
}

variable "mirror_image" {
  description = "Pull the gateway image through an Artifact Registry remote repository in this project instead of straight from ghcr.io."
  type        = bool
  default     = false
}

variable "kms_key_name" {
  description = "Full name of a Cloud KMS key in the same region, to encrypt the database, secrets, bucket and image mirror. Null uses Google-managed keys. See docs/security.md for the grants it needs."
  type        = string
  default     = null
}

variable "deletion_protection" {
  description = "Protect the database from deletion. Set to false and apply before you destroy the deployment."
  type        = bool
  default     = true
}

variable "labels" {
  description = "Labels for cost allocation and ownership."
  type        = map(string)
  default     = {}
}
