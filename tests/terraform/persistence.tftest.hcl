mock_provider "google" {}
mock_provider "random" {}

variables {
  project_id = "example-project"
  region     = "europe-west2"
  models = {
    default = {
      provider = "vertex_ai"
      model_id = "example-model"
    }
  }
}

run "stateless_rejected_in_production" {
  command = plan
  variables {
    profile     = "production"
    networking  = { domain = "gateway.example.com" }
    persistence = { stateless = true }
  }
  expect_failures = [var.persistence]
}

run "stateless_and_existing_database_conflict" {
  command = plan
  variables {
    persistence = { stateless = true, existing_database_url_secret = "db-url" }
  }
  expect_failures = [var.persistence]
}

run "stateless_has_no_database" {
  command = plan
  variables {
    persistence = { stateless = true }
  }

  assert {
    condition     = length(module.persistence) == 0
    error_message = "Stateless mode must not create a database or migration job."
  }

  assert {
    condition     = output.database_instance == null && output.migration_command == null && output.salt_key_secret_id == null
    error_message = "Stateless mode must not report database resources."
  }

  assert {
    condition     = module.networking.network == null
    error_message = "Stateless mode needs no VPC."
  }

  assert {
    condition     = !contains(module.gateway.environment_names, "DATABASE_HOST") && !contains(module.gateway.environment_names, "DATABASE_URL")
    error_message = "Stateless mode must not configure a database."
  }

  assert {
    condition     = anytrue([for l in output.guardrail_coverage.limitations : strcontains(l, "Stateless mode")])
    error_message = "Stateless limitations must be listed."
  }
}

run "existing_database_is_referenced_not_created" {
  command = plan
  variables {
    persistence = { existing_database_url_secret = "db-url" }
  }

  assert {
    condition     = length(module.persistence) == 0
    error_message = "No database may be created when one is supplied."
  }

  assert {
    condition     = contains(module.gateway.environment_names, "DATABASE_URL") && contains(module.gateway.environment_names, "DISABLE_SCHEMA_UPDATE")
    error_message = "The supplied database secret must be referenced and start-up migration disabled."
  }
}

run "minimal_database_defaults" {
  command = plan

  assert {
    condition     = module.persistence[0].public_ip_enabled == false
    error_message = "Cloud SQL must not have a public address."
  }

  assert {
    condition     = module.persistence[0].deletion_protection == false
    error_message = "Minimal is meant to be disposable."
  }

  assert {
    condition     = contains(module.gateway.environment_names, "DISABLE_SCHEMA_UPDATE")
    error_message = "The service must never run migrations at start-up."
  }
}

run "production_database_is_protected" {
  command = plan
  variables {
    profile    = "production"
    networking = { domain = "gateway.example.com" }
  }

  assert {
    condition     = module.persistence[0].deletion_protection == true
    error_message = "Production databases must have deletion protection."
  }

  assert {
    condition     = module.persistence[0].point_in_time_recovery == true
    error_message = "Production databases must have point-in-time recovery."
  }
}

run "customer_managed_key_is_applied_to_database_and_bucket" {
  command = plan
  variables {
    region     = "europe-west2"
    encryption = { kms_key_name = "projects/example/locations/europe-west2/keyRings/gateway/cryptoKeys/data" }
  }

  assert {
    condition     = module.persistence[0].encryption_key_name == "projects/example/locations/europe-west2/keyRings/gateway/cryptoKeys/data"
    error_message = "The database must use the customer-managed key."
  }

  assert {
    condition     = module.gateway.config_bucket_kms_key == "projects/example/locations/europe-west2/keyRings/gateway/cryptoKeys/data"
    error_message = "The configuration bucket must use the customer-managed key."
  }
}

run "customer_managed_key_must_be_in_the_region" {
  command = plan
  variables {
    region     = "europe-west2"
    encryption = { kms_key_name = "projects/example/locations/us-central1/keyRings/gateway/cryptoKeys/data" }
  }
  expect_failures = [var.encryption]
}
