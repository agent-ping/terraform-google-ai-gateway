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

run "streaming_other_than_deny" {
  command = plan
  variables {
    security = { streaming = "buffered" }
  }
  expect_failures = [var.security]
}

run "audit_enforcement_rejected" {
  command = plan
  variables {
    security = { enforcement = "audit" }
  }
  expect_failures = [var.security]
}

run "fail_open_rejected" {
  command = plan
  variables {
    security = { failure_mode = "open" }
  }
  expect_failures = [var.security]
}

run "pii_detect_rejected" {
  command = plan
  variables {
    security = { pii = "detect" }
  }
  expect_failures = [var.security]
}

run "unknown_pii_mode" {
  command = plan
  variables {
    security = { pii = "tokenize" }
  }
  expect_failures = [var.security]
}

run "enabled_with_no_checks" {
  command = plan
  variables {
    security = { prompt_attacks = false, content_safety = false, malicious_uri = false, pii = "off" }
  }
  expect_failures = [var.security]
}

run "redact_creates_templates_and_masks" {
  command = plan
  variables {
    security = { pii = "redact" }
  }

  assert {
    condition     = length(module.security[0].dlp_template_names) == 2
    error_message = "Redaction needs an inspect and a de-identify template."
  }

  assert {
    condition     = yamldecode(output.rendered_litellm_config).guardrails[1].litellm_params.mask_request_content == true
    error_message = "Redaction must mask request content."
  }

  assert {
    condition     = yamldecode(output.rendered_litellm_config).guardrails[1].litellm_params.mask_response_content == true
    error_message = "Redaction must mask response content."
  }
}

run "block_does_not_mask" {
  command = plan

  assert {
    condition     = length(module.security[0].dlp_template_names) == 0
    error_message = "Blocking mode must not create Sensitive Data Protection templates."
  }

  assert {
    condition     = yamldecode(output.rendered_litellm_config).guardrails[1].litellm_params.mask_request_content == false
    error_message = "Blocking mode must not enable masking."
  }
}

run "existing_template_is_reused" {
  command = plan
  variables {
    security = { existing_template_id = "corp-template" }
  }

  assert {
    condition     = output.model_armor_template_id == "corp-template"
    error_message = "The supplied template must be used."
  }

  assert {
    condition     = module.security[0].created == false
    error_message = "No template may be created when one is supplied."
  }
}

run "security_disabled_is_labelled_unprotected" {
  command = plan
  variables {
    security = { enabled = false }
  }

  assert {
    condition     = output.guardrail_coverage.enabled == false && output.model_armor_template_id == null
    error_message = "Disabled security must be reported as such."
  }

  assert {
    condition     = anytrue([for l in output.guardrail_coverage.limitations : strcontains(l, "unprotected proxy")])
    error_message = "Disabled security must be called out in the limitations."
  }

  assert {
    condition     = length(yamldecode(output.rendered_litellm_config).guardrails) == 1
    error_message = "Only the policy hook may remain when Model Armor is off."
  }
}
