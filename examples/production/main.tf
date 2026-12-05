# Production profile: warm Cloud Run instances reachable only through a global
# HTTPS load balancer with Cloud Armor, Cloud SQL with backups and deletion
# protection, Model Armor guardrails, alerting. Single region.
module "ai_gateway" {
  source = "../.."

  project_id = var.project_id
  region     = var.region
  name       = var.name
  profile    = "production"
  labels     = var.labels

  runtime = {
    mirror_image = var.mirror_image
  }

  encryption = {
    kms_key_name = var.kms_key_name
  }

  models = {
    default = {
      provider = "vertex_ai"
      model_id = var.model_id
      location = var.model_location
    }
  }

  security = {
    pii = "block"
  }

  networking = {
    create_network                 = var.existing_network == null
    network                        = try(var.existing_network.network, null)
    subnetwork                     = try(var.existing_network.subnetwork, null)
    create_private_services_access = try(var.existing_network.private_services_access, true)

    domain                = var.domain
    admin_domain          = var.admin_domain
    admin_source_ranges   = var.admin_source_ranges
    admin_iap_members     = var.admin_iap_members
    allowed_source_ranges = var.allowed_source_ranges
    restrict_egress       = var.restrict_egress
  }

  persistence = {
    deletion_protection = var.deletion_protection
  }

  observability = {
    create_alerts         = true
    create_dashboard      = true
    notification_channels = var.notification_channels
  }
}
