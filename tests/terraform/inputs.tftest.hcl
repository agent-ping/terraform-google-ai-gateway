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

run "unknown_profile" {
  command = plan
  variables {
    profile = "enterprise"
  }
  expect_failures = [var.profile]
}

run "enterprise_without_licence" {
  command = plan
  variables {
    edition = { type = "enterprise" }
  }
  expect_failures = [var.edition]
}

run "enterprise_with_licence_reference" {
  command = plan
  variables {
    edition = { type = "enterprise", license_secret = "litellm-license" }
  }
  assert {
    condition     = contains(module.gateway.environment_names, "LITELLM_LICENSE")
    error_message = "The licence secret reference must reach the container."
  }
}

run "oss_has_no_licence_variable" {
  command = plan
  assert {
    condition     = !contains(module.gateway.environment_names, "LITELLM_LICENSE")
    error_message = "The OSS edition must not set a licence."
  }
}

run "empty_models" {
  command = plan
  variables {
    models = {}
  }
  expect_failures = [var.models]
}

run "unsupported_provider" {
  command = plan
  variables {
    models = {
      default = { provider = "openai", model_id = "example-model", api_key_secret = "openai-key" }
    }
  }
  expect_failures = [var.models]
}

run "image_without_digest" {
  command = plan
  variables {
    runtime = { image = "ghcr.io/berriai/litellm:latest" }
  }
  expect_failures = [var.runtime]
}

run "max_instances_out_of_range" {
  command = plan
  variables {
    runtime = { max_instances = 500 }
  }
  expect_failures = [var.runtime]
}

run "min_above_max" {
  command = plan
  variables {
    runtime = { min_instances = 5, max_instances = 2 }
  }
  expect_failures = [var.runtime]
}

run "invalid_project_id" {
  command = plan
  variables {
    project_id = "Bad_Project"
  }
  expect_failures = [var.project_id]
}
