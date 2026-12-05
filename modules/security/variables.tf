variable "project_id" { type = string }

variable "location" {
  description = "Model Armor location; the template and the sanitisation endpoint are regional."
  type        = string
}

variable "name" { type = string }
variable "labels" { type = map(string) }

variable "runtime_member" {
  description = "IAM member (serviceAccount:…) allowed to call the sanitisation API."
  type        = string
}

variable "template_id" {
  description = "Short ID of the Model Armor template to create or, with create_template = false, to use."
  type        = string
}

variable "create_template" {
  description = "False uses an existing template; its filters are then the caller's responsibility."
  type        = bool
}

variable "prompt_attacks" { type = bool }
variable "content_safety" { type = bool }
variable "malicious_uri" { type = bool }

variable "pii" {
  description = "off, block or redact."
  type        = string
}

variable "pii_info_types" { type = list(string) }
variable "confidence_level" { type = string }

variable "grant_dlp_to_armor_sa" {
  description = "Grant the Model Armor service agent access to the Sensitive Data Protection templates used for redaction."
  type        = bool
}
