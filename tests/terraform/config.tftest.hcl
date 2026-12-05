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

run "rendered_config" {
  command = plan

  assert {
    condition     = can(yamldecode(output.rendered_litellm_config))
    error_message = "The rendered config must be valid YAML."
  }

  assert {
    condition     = yamldecode(output.rendered_litellm_config).guardrails[0].litellm_params.guardrail == "gateway_policy.GatewayPolicy"
    error_message = "The stream-deny policy hook must be the first guardrail."
  }

  assert {
    condition     = yamldecode(output.rendered_litellm_config).guardrails[0].litellm_params.default_on == true
    error_message = "The policy hook must run on every request."
  }

  assert {
    condition     = yamldecode(output.rendered_litellm_config).guardrails[1].litellm_params.guardrail == "model_armor"
    error_message = "Model Armor must be configured."
  }

  assert {
    condition     = yamldecode(output.rendered_litellm_config).guardrails[1].litellm_params.default_on == true
    error_message = "Model Armor must run on every request without the client asking."
  }

  assert {
    condition     = yamldecode(output.rendered_litellm_config).guardrails[1].litellm_params.fail_on_error == true
    error_message = "Model Armor must fail closed."
  }

  assert {
    condition     = yamldecode(output.rendered_litellm_config).guardrails[1].litellm_params.mode == ["pre_call", "post_call"]
    error_message = "Both input and output must be inspected."
  }

  assert {
    condition     = yamldecode(output.rendered_litellm_config).guardrails[1].litellm_params.location == "europe-west2"
    error_message = "The guardrail must call Model Armor in the deployment region."
  }

  assert {
    condition     = yamldecode(output.rendered_litellm_config).general_settings.master_key == "os.environ/LITELLM_MASTER_KEY"
    error_message = "The master key must be an environment reference."
  }

  assert {
    condition     = yamldecode(output.rendered_litellm_config).general_settings.disable_prisma_schema_update == true
    error_message = "Start-up migrations must be disabled; values must keep their YAML types."
  }

  assert {
    condition     = yamldecode(output.rendered_litellm_config).litellm_settings.turn_off_message_logging == true
    error_message = "Message logging must be off."
  }

  assert {
    condition     = yamldecode(output.rendered_litellm_config).model_list[0].litellm_params.model == "vertex_ai/example-model"
    error_message = "The model alias must map to the Vertex AI model."
  }

  assert {
    condition     = !can(regex("sk-[A-Za-z0-9]", output.rendered_litellm_config))
    error_message = "No API key may appear in the rendered config."
  }

  assert {
    condition     = !can(regex("postgres(ql)?://", output.rendered_litellm_config))
    error_message = "No database URL may appear in the rendered config."
  }

  assert {
    condition     = !can(regex("BEGIN [A-Z ]*PRIVATE KEY", output.rendered_litellm_config))
    error_message = "No private key may appear in the rendered config."
  }
}

run "model_location_override" {
  command = plan
  variables {
    models = {
      default = { provider = "vertex_ai", model_id = "example-model", location = "global" }
    }
  }

  assert {
    condition     = yamldecode(output.rendered_litellm_config).model_list[0].litellm_params.vertex_location == "global"
    error_message = "A per-model location must override the region."
  }
}
