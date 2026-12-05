variable "project_id" { type = string }
variable "name" { type = string }
variable "service_name" { type = string }
variable "max_instances" { type = number }
variable "create_alerts" { type = bool }
variable "create_dashboard" { type = bool }
variable "notification_channels" { type = list(string) }
variable "guardrails_enabled" { type = bool }
