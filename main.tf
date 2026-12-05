resource "google_project_service" "required" {
  for_each = var.enable_apis ? local.required_apis : toset([])

  project            = var.project_id
  service            = each.value
  disable_on_destroy = false
}

# Optional pull-through mirror, so a start does not depend on reaching
# ghcr.io and the image bytes are cached in the project.
resource "google_artifact_registry_repository" "mirror" {
  count = var.runtime.mirror_image ? 1 : 0

  project       = var.project_id
  location      = var.region
  repository_id = "${var.name}-image-mirror"
  description   = "Pull-through mirror of ghcr.io for the AI gateway image."
  format        = "DOCKER"
  mode          = "REMOTE_REPOSITORY"
  kms_key_name  = var.encryption.kms_key_name
  labels        = local.labels

  remote_repository_config {
    docker_repository {
      custom_repository {
        uri = "https://ghcr.io"
      }
    }
  }

  depends_on = [google_project_service.required]
}

# Runtime identity for the gateway service and the migration job. It is the
# only principal this module grants access to models, guardrails and secrets.
resource "google_service_account" "runtime" {
  project      = var.project_id
  account_id   = "${var.name}-sa"
  display_name = "AI gateway runtime (${var.name})"

  depends_on = [google_project_service.required]
}

resource "google_project_iam_member" "runtime_vertex" {
  project = var.project_id
  role    = "roles/aiplatform.user"
  member  = google_service_account.runtime.member
}

module "networking" {
  source = "./modules/networking"

  project_id = var.project_id
  region     = var.region
  name       = var.name

  attach_vpc                     = local.attach_vpc
  create_network                 = var.networking.create_network
  network                        = var.networking.network
  subnetwork                     = var.networking.subnetwork
  subnet_cidr                    = var.networking.subnet_cidr
  create_private_services_access = local.manage_database && var.networking.create_private_services_access

  create_load_balancer  = local.use_load_balancer
  domain                = var.networking.domain
  admin_domain          = var.networking.admin_domain
  allowed_source_ranges = var.networking.allowed_source_ranges
  admin_source_ranges   = var.networking.admin_source_ranges
  admin_iap_members     = var.networking.admin_iap_members
  restrict_egress       = var.networking.restrict_egress
  guardrail_location    = var.security.enabled ? local.security_location : null
  rate_limit_per_minute = var.networking.rate_limit_per_minute
  inference_paths       = local.inference_paths
  cloud_run_service     = module.gateway.service_name

  depends_on = [google_project_service.required]
}

module "security" {
  source = "./modules/security"
  count  = var.security.enabled ? 1 : 0

  project_id            = var.project_id
  location              = local.security_location
  name                  = var.name
  labels                = local.labels
  runtime_member        = google_service_account.runtime.member
  template_id           = local.model_armor_template_id
  create_template       = var.security.existing_template_id == null
  prompt_attacks        = var.security.prompt_attacks
  content_safety        = var.security.content_safety
  malicious_uri         = var.security.malicious_uri
  pii                   = var.security.pii
  pii_info_types        = var.security.pii_info_types
  confidence_level      = var.security.confidence_level
  grant_dlp_to_armor_sa = var.security.pii == "redact" && var.security.existing_template_id == null

  depends_on = [google_project_service.required]
}

module "persistence" {
  source = "./modules/persistence"
  count  = local.manage_database ? 1 : 0

  project_id = var.project_id
  region     = var.region
  name       = var.name
  labels     = local.labels

  network                     = module.networking.network
  subnetwork                  = module.networking.subnetwork
  private_services_connection = module.networking.private_services_connection

  tier                  = coalesce(var.persistence.tier, local.defaults.db_tier)
  disk_size_gb          = var.persistence.disk_size_gb
  availability_type     = var.persistence.availability_type
  backup_retention_days = var.persistence.backup_retention_days
  point_in_time         = local.defaults.point_in_time
  restrict_egress       = var.networking.restrict_egress
  kms_key_name          = var.encryption.kms_key_name
  deletion_protection   = coalesce(var.persistence.deletion_protection, local.defaults.deletion_protection)

  image                   = local.image
  runtime_service_account = google_service_account.runtime.email
  runtime_member          = google_service_account.runtime.member
  run_migrations_on_apply = var.persistence.run_migrations_on_apply
  credentials_version     = var.persistence.credentials_version

  depends_on = [google_project_service.required]
}

module "gateway" {
  source = "./modules/gateway"

  project_id = var.project_id
  region     = var.region
  name       = var.name
  labels     = local.labels

  image                   = local.image
  cpu                     = var.runtime.cpu
  memory                  = var.runtime.memory
  min_instances           = local.min_instances
  max_instances           = local.max_instances
  concurrency             = var.runtime.concurrency
  request_timeout_seconds = var.runtime.request_timeout_seconds
  ui_enabled              = var.runtime.ui_enabled

  runtime_service_account = google_service_account.runtime.email
  runtime_member          = google_service_account.runtime.member

  behind_load_balancer = local.use_load_balancer
  attach_vpc           = local.attach_vpc
  restrict_egress      = var.networking.restrict_egress
  kms_key_name         = var.encryption.kms_key_name

  guardrail_private_endpoint = module.networking.guardrail_private_endpoint
  network                    = module.networking.network
  subnetwork                 = module.networking.subnetwork

  litellm_config = local.litellm_config_yaml
  policy_hook    = file("${path.module}/config/gateway_policy.py")

  database = local.manage_database ? {
    host            = module.persistence[0].private_ip_address
    name            = module.persistence[0].database_name
    user            = module.persistence[0].database_user
    password_secret = module.persistence[0].database_password_secret_id
    migration_run   = module.persistence[0].migration_run_id
  } : null
  existing_database_url_secret = var.persistence.existing_database_url_secret

  master_key_secret   = var.persistence.master_key_secret
  salt_key_secret     = var.persistence.salt_key_secret
  license_secret      = var.edition.license_secret
  credentials_version = var.persistence.credentials_version

  # The service must not take traffic before its guardrail template and the
  # grant to call it exist; until then every request would be denied.
  depends_on = [
    google_project_service.required,
    google_project_iam_member.runtime_vertex,
    module.security,
  ]
}

module "observability" {
  source = "./modules/observability"

  project_id            = var.project_id
  name                  = var.name
  service_name          = module.gateway.service_name
  max_instances         = local.max_instances
  create_alerts         = var.observability.create_alerts
  create_dashboard      = var.observability.create_dashboard
  notification_channels = var.observability.notification_channels
  guardrails_enabled    = var.security.enabled

  depends_on = [google_project_service.required]
}
