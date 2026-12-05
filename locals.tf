locals {
  profile_defaults = {
    minimal = {
      min_instances       = 0
      max_instances       = 2
      db_tier             = "db-f1-micro"
      deletion_protection = false
      point_in_time       = false
      ingress             = "direct"
    }
    production = {
      min_instances       = 2
      max_instances       = 10
      db_tier             = "db-custom-2-7680"
      deletion_protection = true
      point_in_time       = true
      ingress             = "load_balancer"
    }
  }
  defaults = local.profile_defaults[var.profile]

  labels = merge(var.labels, {
    managed-by = "terraform"
    module     = "ai-gateway"
  })

  ingress           = coalesce(var.networking.ingress, local.defaults.ingress)
  use_load_balancer = local.ingress == "load_balancer"

  stateless       = var.persistence.stateless
  manage_database = !local.stateless && var.persistence.existing_database_url_secret == null
  attach_vpc      = !local.stateless

  min_instances = coalesce(var.runtime.min_instances, local.defaults.min_instances)
  max_instances = coalesce(var.runtime.max_instances, local.defaults.max_instances)

  # With the mirror on, the same digest is pulled through Artifact Registry.
  # The repository is referenced so nothing uses the path before it exists.
  image = var.runtime.mirror_image ? "${var.region}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.mirror[0].repository_id}/${trimprefix(var.runtime.image, "ghcr.io/")}" : var.runtime.image

  security_location = coalesce(var.security.location, var.region)
  guardrail_name    = "model-armor"

  # Known from inputs alone, so the rendered config never depends on a resource.
  model_armor_template_id = coalesce(var.security.existing_template_id, "${var.name}-guardrail")
  policy_hook_name        = "gateway-policy"

  # Paths reachable on the inference host when the load balancer is used.
  # Everything else is denied by Cloud Armor before it reaches LiteLLM.
  inference_paths = [
    "/v1/chat/completions",
    "/chat/completions",
    "/v1/models",
    "/models",
    "/health/liveliness",
  ]

  required_apis = toset(concat(
    [
      "aiplatform.googleapis.com",
      "iam.googleapis.com",
      "logging.googleapis.com",
      "monitoring.googleapis.com",
      "run.googleapis.com",
      "secretmanager.googleapis.com",
      "storage.googleapis.com",
    ],
    var.security.enabled ? ["modelarmor.googleapis.com"] : [],
    var.security.enabled && var.security.pii == "redact" ? ["dlp.googleapis.com"] : [],
    local.attach_vpc || local.use_load_balancer ? ["compute.googleapis.com"] : [],
    local.manage_database ? ["sqladmin.googleapis.com", "servicenetworking.googleapis.com"] : [],
    var.runtime.mirror_image ? ["artifactregistry.googleapis.com"] : [],
    length(var.networking.admin_iap_members) > 0 ? ["iap.googleapis.com"] : [],
    var.networking.restrict_egress && var.security.enabled ? ["dns.googleapis.com", "networkconnectivity.googleapis.com"] : [],
  ))

  limitations = concat(
    [
      "Each profile has been tested end to end against live deployments, but not under load.",
      "Guardrails reduce risk; they do not detect every prompt attack, PII pattern or unsafe output.",
      "Only /v1/chat/completions (non-streaming) and /v1/models are supported. Requests with stream=true are rejected.",
      "A LiteLLM administrator can exempt a key or team from default guardrails through key or team metadata. Protect the master key and admin access accordingly.",
      "Applications that call model providers directly with their own credentials are outside the gateway's control.",
    ],
    var.security.enabled ? [] : ["security.enabled is false: this deployment is an unprotected proxy, not a secure gateway."],
    local.use_load_balancer ? [] : ["Direct ingress exposes every LiteLLM route on the Cloud Run URL. There is no path allowlist, source-range filter or Cloud Armor rate limit; authentication relies on LiteLLM keys alone."],
    local.stateless ? ["Stateless mode: no virtual keys, budgets, teams, spend tracking or UI configuration. Clients must use the master key."] : [],
  )
}
