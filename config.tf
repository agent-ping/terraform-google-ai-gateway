# Renders the LiteLLM configuration. It holds references to environment
# variables only; no credential value is ever written here.
locals {
  litellm_config = {
    model_list = [
      for alias in sort(keys(var.models)) : {
        model_name = alias
        litellm_params = {
          model           = "vertex_ai/${var.models[alias].model_id}"
          vertex_project  = var.project_id
          vertex_location = coalesce(var.models[alias].location, var.region)
        }
      }
    ]

    guardrails = concat(
      [
        {
          guardrail_name = local.policy_hook_name
          litellm_params = {
            guardrail  = "gateway_policy.GatewayPolicy"
            mode       = "pre_call"
            default_on = true
          }
        },
      ],
      var.security.enabled ? [
        {
          guardrail_name = local.guardrail_name
          litellm_params = {
            guardrail             = "model_armor"
            mode                  = ["pre_call", "post_call"]
            template_id           = local.model_armor_template_id
            project_id            = var.project_id
            location              = local.security_location
            default_on            = true
            fail_on_error         = true
            mask_request_content  = var.security.pii == "redact"
            mask_response_content = var.security.pii == "redact"
            sanitize_error_detail = true
          }
        },
      ] : [],
    )

    litellm_settings = {
      turn_off_message_logging = true
      json_logs                = true
      num_retries              = 1
      request_timeout          = var.runtime.request_timeout_seconds
    }

    # Indexing a tuple (rather than a conditional) lets the two shapes differ.
    general_settings = merge(
      {
        master_key = "os.environ/LITELLM_MASTER_KEY"
      },
      # LiteLLM only enforces this with an Enterprise licence. The OSS build
      # logs a warning on every request and ignores it, so it is left out.
      [{}, { max_request_size_mb = var.runtime.max_request_size_mb }][var.edition.type == "enterprise" ? 1 : 0],
      [
        {
          disable_prisma_schema_update   = true
          database_connection_pool_limit = 10
        },
        {},
      ][local.stateless ? 1 : 0],
    )
  }

  litellm_config_yaml = templatefile("${path.module}/config/litellm.yaml.tftpl", {
    config = local.litellm_config
  })
}
