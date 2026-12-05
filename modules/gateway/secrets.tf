locals {
  has_database      = var.database != null || var.existing_database_url_secret != null
  create_master_key = var.master_key_secret == null
  create_salt_key   = local.has_database && var.salt_key_secret == null

  master_key_secret = local.create_master_key ? google_secret_manager_secret.master_key[0].secret_id : var.master_key_secret
  salt_key_secret   = !local.has_database ? null : (local.create_salt_key ? google_secret_manager_secret.salt_key[0].secret_id : var.salt_key_secret)

  # Secrets the runtime identity must be able to read. Keys are static so the
  # set is known at plan time even when the secrets are created in this apply.
  secret_access = merge(
    { master_key = local.master_key_secret },
    local.has_database ? { salt_key = local.salt_key_secret } : {},
    var.existing_database_url_secret != null ? { database_url = var.existing_database_url_secret } : {},
    var.license_secret != null ? { license = var.license_secret } : {},
  )
}

# Generated keys exist only during an apply and reach Secret Manager through
# write-only arguments, so they are never stored in state or shown in a plan.
ephemeral "random_password" "master_key" {
  length  = 48
  special = false
}

ephemeral "random_password" "salt_key" {
  length  = 48
  special = false
}

resource "google_secret_manager_secret" "master_key" {
  count = local.create_master_key ? 1 : 0

  project   = var.project_id
  secret_id = "${var.name}-master-key"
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

resource "google_secret_manager_secret_version" "master_key" {
  count = local.create_master_key ? 1 : 0

  secret                 = google_secret_manager_secret.master_key[0].id
  secret_data_wo         = "sk-${ephemeral.random_password.master_key.result}"
  secret_data_wo_version = var.credentials_version
}

# The salt key encrypts provider credentials stored in the database. Rotating
# it makes previously stored credentials unreadable, so it has no version knob.
resource "google_secret_manager_secret" "salt_key" {
  count = local.create_salt_key ? 1 : 0

  project   = var.project_id
  secret_id = "${var.name}-salt-key"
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

resource "google_secret_manager_secret_version" "salt_key" {
  count = local.create_salt_key ? 1 : 0

  secret                 = google_secret_manager_secret.salt_key[0].id
  secret_data_wo         = "sk-${ephemeral.random_password.salt_key.result}"
  secret_data_wo_version = 1
}

resource "google_secret_manager_secret_iam_member" "runtime" {
  for_each = local.secret_access

  project   = var.project_id
  secret_id = each.value
  role      = "roles/secretmanager.secretAccessor"
  member    = var.runtime_member
}
