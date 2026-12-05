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

variable "labels" {
  description = "Labels for cost allocation and ownership."
  type        = map(string)
  default     = {}
}
