# ADR 0002: Use the upstream Model Armor adapter plus a small policy hook

- Status: accepted, pending live verification
- Date: 2026-12-05

## Context

Guardrails must come from Google Model Armor, be enforced by LiteLLM, and work without an Enterprise licence. The source of LiteLLM v1.112.2 was read to establish what the OSS build can do.

Findings from source:

- The Model Armor adapter lives in `litellm/proxy/guardrails/guardrail_hooks/model_armor/`, outside the `enterprise` directory, and contains no licence check.
- It authenticates through the same path as Vertex AI, so the Cloud Run service account is used.
- `fail_on_error` defaults to true: API errors deny the request.
- Any `MATCH_FOUND` verdict blocks. With `mask_request_content` or `mask_response_content`, Sensitive Data Protection de-identification results are applied instead of blocking.
- A guardrail with `default_on: true` runs without the client asking. The request body cannot switch it off. Key or team metadata set by an administrator (`disable_global_guardrails`, `opted_out_global_guardrails`) can.
- The pre-call hook logs "not running guardrail. No messages in data" and passes the request when there are no chat messages, which matters for endpoints other than chat completions.
- Route controls (`allowed_routes`, `public_routes`, `admin_only_routes`) and per-key or per-team guardrail controls are documented as Enterprise features.
- Custom guardrails are an OSS extension point: a class named in `config.yaml` is loaded from a Python file in the same directory as the config.

## Decision

1. Configure the upstream `model_armor` guardrail with `default_on: true`, `fail_on_error: true` and modes `pre_call` and `post_call`.
2. Enforce "no streaming" with a custom guardrail, `config/gateway_policy.py`, mounted beside `config.yaml`. It rejects `stream: true` and contains no detection logic.
3. Restrict reachable paths at the load balancer with Cloud Armor rather than with Enterprise route controls. The minimal profile has no load balancer and therefore no path restriction; this is a documented limitation, not a hidden gap.
4. Accept only `enforcement = "block"` and `failure_mode = "closed"` in this release. The adapter has a `logging_only` mode, but its behaviour was not tested, so audit-only is rejected at plan time.
5. Never create Model Armor floor settings. They apply to other workloads in the project or organisation and would inspect Vertex AI traffic a second time.

## Not yet proven

None of this has run. The discovery gate requires an OSS-only smoke test against a real project, which is recorded as not run in `tests/STATUS.md`. Until it passes, every guardrail capability is `preview`.

## Consequences

- No custom image is needed.
- The policy hook is code the gateway executes, so write access to the config bucket is as sensitive as access to the service.
- Anyone holding the master key can exempt a key from guardrails. `docs/security.md` treats the master key as the security boundary.
