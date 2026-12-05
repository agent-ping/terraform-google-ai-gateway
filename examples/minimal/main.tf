# Minimal profile: one scale-to-zero Cloud Run service on its own URL, the
# smallest Cloud SQL instance, Model Armor guardrails. For evaluation, not
# production: there is no load balancer, path allowlist or Cloud Armor.
module "ai_gateway" {
  source = "../.."

  project_id = var.project_id
  region     = var.region
  name       = var.name
  profile    = "minimal"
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
}
