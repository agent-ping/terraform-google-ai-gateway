locals {
  port = 4000

  plain_env = merge(
    {
      LITELLM_MODE = "PRODUCTION"
      # Forces a new revision when the mounted files change.
      CONFIG_SHA256 = local.config_hash
      NO_DOCS       = "True"
      # Rolls a new revision when generated credentials are rotated.
      CREDENTIALS_VERSION = tostring(var.credentials_version)
      NO_REDOC            = "True"
    },
    var.ui_enabled ? {} : { DISABLE_ADMIN_UI = "True" },
    # Without internet access the price list must come from the image.
    var.restrict_egress ? { LITELLM_LOCAL_MODEL_COST_MAP = "True" } : {},
    # Running instances keep the address they first resolved, so a new or
    # changed private guardrail endpoint has to roll a new revision.
    var.guardrail_private_endpoint == null ? {} : { GUARDRAIL_PRIVATE_ENDPOINT = var.guardrail_private_endpoint },
    local.has_database ? { DISABLE_SCHEMA_UPDATE = "true" } : {},
    var.database == null ? {} : {
      DATABASE_HOST = var.database.host
      DATABASE_PORT = "5432"
      DATABASE_NAME = var.database.name
      DATABASE_USER = var.database.user
      # Ties each revision to a completed migration run.
      MIGRATION_RUN = var.database.migration_run
    },
  )

  secret_env = merge(
    { LITELLM_MASTER_KEY = local.master_key_secret },
    local.has_database ? { LITELLM_SALT_KEY = local.salt_key_secret } : {},
    var.database == null ? {} : { DATABASE_PASSWORD = var.database.password_secret },
    var.existing_database_url_secret == null ? {} : { DATABASE_URL = var.existing_database_url_secret },
    var.license_secret == null ? {} : { LITELLM_LICENSE = var.license_secret },
  )
}

resource "google_cloud_run_v2_service" "gateway" {
  project  = var.project_id
  location = var.region
  name     = var.name
  labels   = var.labels

  # State lives in Cloud SQL, which carries its own deletion protection.
  deletion_protection = false

  ingress              = var.behind_load_balancer ? "INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER" : "INGRESS_TRAFFIC_ALL"
  default_uri_disabled = var.behind_load_balancer

  # Callers authenticate with LiteLLM keys, not Google identities, so the
  # Cloud Run invoker check is switched off instead of granting allUsers.
  invoker_iam_disabled = true

  template {
    service_account                  = var.runtime_service_account
    timeout                          = "${var.request_timeout_seconds}s"
    max_instance_request_concurrency = var.concurrency
    execution_environment            = "EXECUTION_ENVIRONMENT_GEN2"
    labels                           = var.labels

    scaling {
      min_instance_count = var.min_instances
      max_instance_count = var.max_instances
    }

    dynamic "vpc_access" {
      for_each = var.attach_vpc ? [1] : []
      content {
        egress = var.restrict_egress ? "ALL_TRAFFIC" : "PRIVATE_RANGES_ONLY"
        network_interfaces {
          network    = var.network
          subnetwork = var.subnetwork
        }
      }
    }

    containers {
      name  = "litellm"
      image = var.image
      args  = ["proxy", "--config", "${local.config_mount_path}/${local.config_file}", "--port", tostring(local.port)]

      ports {
        container_port = local.port
      }

      resources {
        limits = {
          cpu    = var.cpu
          memory = var.memory
        }
        # Warm instances keep their CPU so background writes (spend logs)
        # complete; scale-to-zero deployments are billed per request.
        cpu_idle          = var.min_instances == 0
        startup_cpu_boost = true
      }

      dynamic "env" {
        for_each = local.plain_env
        content {
          name  = env.key
          value = env.value
        }
      }

      dynamic "env" {
        for_each = local.secret_env
        content {
          name = env.key
          value_source {
            secret_key_ref {
              secret  = env.value
              version = "latest"
            }
          }
        }
      }

      volume_mounts {
        name       = "config"
        mount_path = local.config_mount_path
      }

      startup_probe {
        period_seconds    = 10
        timeout_seconds   = 5
        failure_threshold = 24
        http_get {
          path = "/health/readiness"
          port = local.port
        }
      }

      liveness_probe {
        period_seconds    = 30
        timeout_seconds   = 5
        failure_threshold = 3
        http_get {
          path = "/health/liveliness"
          port = local.port
        }
      }
    }

    volumes {
      name = "config"
      gcs {
        bucket    = google_storage_bucket.config.name
        read_only = true
      }
    }
  }

  depends_on = [
    google_storage_bucket_object.config,
    google_storage_bucket_object.policy_hook,
    google_storage_bucket_iam_member.runtime,
    google_secret_manager_secret_iam_member.runtime,
    google_secret_manager_secret_version.master_key,
    google_secret_manager_secret_version.salt_key,
  ]
}
