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

run "minimal_defaults_plan" {
  command = plan

  assert {
    condition     = output.enabled_integrations.agentping == false
    error_message = "Agent Ping export must be off by default."
  }

  assert {
    condition     = output.guardrail_coverage.enabled && output.guardrail_coverage.failure_mode == "closed"
    error_message = "Guardrails must be on and fail closed by default."
  }

  assert {
    condition     = output.guardrail_coverage.streaming == "deny"
    error_message = "Streaming must be denied by default."
  }

  assert {
    condition     = output.guardrail_coverage.verified_status == "preview"
    error_message = "Nothing may be reported as verified before live tests exist."
  }

  assert {
    condition     = !contains(module.gateway.environment_names, "AGENTPING_API_KEY")
    error_message = "No Agent Ping credential may be configured."
  }
}

run "agentping_cannot_be_enabled" {
  command = plan

  variables {
    agentping = { enabled = true }
  }

  expect_failures = [var.agentping]
}

run "payload_logging_rejected" {
  command = plan

  variables {
    observability = { log_payloads = true }
  }

  expect_failures = [var.observability]
}

run "outputs_hold_references_not_values" {
  command = plan

  assert {
    condition     = output.master_key_secret_id == "ai-gateway-master-key"
    error_message = "master_key_secret_id must be a Secret Manager ID."
  }

  assert {
    condition     = output.database_password_secret_id == "ai-gateway-db-password"
    error_message = "database_password_secret_id must be a Secret Manager ID."
  }
}

run "image_mirror_rewrites_the_image_and_keeps_the_digest" {
  command = plan
  variables {
    runtime = { mirror_image = true }
  }

  assert {
    condition     = can(regex("^[a-z0-9-]+-docker\\.pkg\\.dev/[^/]+/ai-gateway-image-mirror/berriai/litellm@sha256:[0-9a-f]{64}$", output.image))
    error_message = "The mirrored image must point at the Artifact Registry remote repository and keep the digest."
  }

  assert {
    condition     = length(google_artifact_registry_repository.mirror) == 1
    error_message = "The mirror repository must be created."
  }
}

run "image_mirror_rejects_other_registries" {
  command = plan
  variables {
    runtime = {
      mirror_image = true
      image        = "docker.io/library/example@sha256:3c608333c550304e7fbfa2bcfc0cb9d6a901bba99d9b797d0ea1e3dcb268ed6f"
    }
  }
  expect_failures = [var.runtime]
}
