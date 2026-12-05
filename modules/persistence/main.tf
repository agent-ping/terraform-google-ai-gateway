locals {
  database_name = "litellm"
  database_user = "litellm"
}

# Cloud SQL reserves a deleted instance name for a week; the suffix lets a
# destroy and re-create succeed without waiting.
resource "random_id" "instance" {
  byte_length = 2
}

resource "google_sql_database_instance" "this" {
  project             = var.project_id
  region              = var.region
  name                = "${var.name}-db-${random_id.instance.hex}"
  database_version    = "POSTGRES_16"
  encryption_key_name = var.kms_key_name
  deletion_protection = var.deletion_protection

  settings {
    edition                     = "ENTERPRISE"
    tier                        = var.tier
    availability_type           = var.availability_type
    disk_type                   = "PD_SSD"
    disk_size                   = var.disk_size_gb
    disk_autoresize             = true
    deletion_protection_enabled = var.deletion_protection
    user_labels                 = var.labels

    ip_configuration {
      ipv4_enabled    = false
      private_network = var.network
      ssl_mode        = "ENCRYPTED_ONLY"
    }

    backup_configuration {
      enabled                        = true
      point_in_time_recovery_enabled = var.point_in_time
      start_time                     = "02:00"

      backup_retention_settings {
        retained_backups = var.backup_retention_days
        retention_unit   = "COUNT"
      }
    }

    maintenance_window {
      day          = 7
      hour         = 3
      update_track = "stable"
    }

    insights_config {
      query_insights_enabled  = true
      record_application_tags = false
      record_client_address   = false
    }

    database_flags {
      name  = "log_connections"
      value = "on"
    }

    database_flags {
      name  = "log_disconnections"
      value = "on"
    }

    database_flags {
      name  = "log_checkpoints"
      value = "on"
    }

    database_flags {
      name  = "log_lock_waits"
      value = "on"
    }

    database_flags {
      name  = "log_temp_files"
      value = "0"
    }
  }

  lifecycle {
    precondition {
      condition     = var.network != null
      error_message = "A network is required for the private Cloud SQL instance."
    }
  }

  timeouts {
    create = "60m"
    update = "60m"
    delete = "30m"
  }

  # Referencing the connection ID orders creation after private services access.
  depends_on = [terraform_data.private_services]
}

resource "terraform_data" "private_services" {
  input = var.private_services_connection
}

resource "google_sql_database" "litellm" {
  project  = var.project_id
  instance = google_sql_database_instance.this.name
  name     = local.database_name
}

# The password exists only for the duration of an apply. It is written to
# Cloud SQL and Secret Manager through write-only arguments and is never
# stored in state or shown in a plan.
ephemeral "random_password" "database" {
  length  = 40
  special = false
}

resource "google_sql_user" "litellm" {
  project             = var.project_id
  instance            = google_sql_database_instance.this.name
  name                = local.database_user
  password_wo         = ephemeral.google_secret_manager_secret_version.database_password.secret_data
  password_wo_version = var.credentials_version

  # The user owns the schema once migrations have run, so it cannot be
  # dropped on its own. It goes with the instance instead.
  deletion_policy = "ABANDON"
}

# The stored secret is the one source of the password. The database user is
# set from what was stored, never from a second generated value, so an apply
# that stops part-way and is run again cannot leave the two out of step.
ephemeral "google_secret_manager_secret_version" "database_password" {
  project = var.project_id
  secret  = google_secret_manager_secret.database_password.secret_id
  version = google_secret_manager_secret_version.database_password.version
}

resource "google_secret_manager_secret" "database_password" {
  project   = var.project_id
  secret_id = "${var.name}-db-password"
  labels    = var.labels

  # A customer-managed key is regional, so the secret is pinned to the region.
  # Changing this replaces the secret, which generates a new value.
  replication {
    dynamic "auto" {
      for_each = var.kms_key_name == null ? [1] : []
      content {}
    }

    dynamic "user_managed" {
      for_each = var.kms_key_name == null ? [] : [1]
      content {
        replicas {
          location = var.region
          customer_managed_encryption {
            kms_key_name = var.kms_key_name
          }
        }
      }
    }
  }
}

resource "google_secret_manager_secret_version" "database_password" {
  secret                 = google_secret_manager_secret.database_password.id
  secret_data_wo         = ephemeral.random_password.database.result
  secret_data_wo_version = var.credentials_version
}

resource "google_secret_manager_secret_iam_member" "database_password" {
  project   = var.project_id
  secret_id = google_secret_manager_secret.database_password.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = var.runtime_member
}
