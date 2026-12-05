# Schema migrations run as a one-shot job, never at service start-up, so
# replicas cannot migrate concurrently.
resource "google_cloud_run_v2_job" "migrations" {
  project             = var.project_id
  location            = var.region
  name                = "${var.name}-migrations"
  labels              = var.labels
  deletion_protection = false

  template {
    task_count  = 1
    parallelism = 1

    template {
      service_account = var.runtime_service_account
      max_retries     = 0
      timeout         = "900s"

      vpc_access {
        egress = var.restrict_egress ? "ALL_TRAFFIC" : "PRIVATE_RANGES_ONLY"
        network_interfaces {
          network    = var.network
          subnetwork = var.subnetwork
        }
      }

      containers {
        image = var.image
        args  = ["migrations"]

        resources {
          limits = {
            cpu    = "1"
            memory = "4Gi"
          }
        }

        env {
          name  = "DATABASE_HOST"
          value = google_sql_database_instance.this.private_ip_address
        }
        env {
          name  = "DATABASE_PORT"
          value = "5432"
        }
        env {
          name  = "DATABASE_USER"
          value = google_sql_user.litellm.name
        }
        env {
          name  = "DATABASE_NAME"
          value = google_sql_database.litellm.name
        }
        env {
          name = "DATABASE_PASSWORD"
          value_source {
            secret_key_ref {
              secret  = google_secret_manager_secret.database_password.secret_id
              version = "latest"
            }
          }
        }
      }
    }
  }

  depends_on = [
    google_secret_manager_secret_version.database_password,
    google_secret_manager_secret_iam_member.database_password,
  ]
}

locals {
  migration_command = "gcloud run jobs execute ${google_cloud_run_v2_job.migrations.name} --project ${var.project_id} --region ${var.region} --wait"
}

# Runs the job once per image digest (and again if credentials rotate). It
# needs the gcloud CLI where Terraform runs. With run_migrations_on_apply =
# false, run the migration_command output yourself before sending traffic.
resource "terraform_data" "run_migrations" {
  count = var.run_migrations_on_apply ? 1 : 0

  triggers_replace = {
    image       = var.image
    job         = google_cloud_run_v2_job.migrations.id
    credentials = var.credentials_version
  }

  provisioner "local-exec" {
    command = local.migration_command
  }
}
