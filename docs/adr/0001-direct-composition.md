# ADR 0001: Compose Google resources directly instead of wrapping the upstream module

- Status: accepted
- Date: 2026-12-05

## Context

LiteLLM publishes an official Terraform module for Google Cloud, `BerriAI/litellm/google` (v1.112.2 at the time of writing, a read-only mirror of `litellm/deploy/terraform/litellm/gcp` in the main repository). The preference was to compose it if image pinning, IAM, ingress and configuration could be controlled.

Reading its source at v1.112.2 showed:

| Aspect | Upstream module | Needed here |
|---|---|---|
| Provider | `google ~> 6.10` | 8.x (current major) |
| Shape | Always three Cloud Run services (gateway, backend, UI), a writer and a read replica, Memorystore, a VPC connector | One small service for the minimal profile |
| Guardrails | None | Model Armor template, IAM and config |
| Edge | Global load balancer, no Cloud Armor | Cloud Armor path allowlist and rate limit |
| Credentials | `random_password` stored in state | Nothing secret in state |
| Invoker | `allUsers` granted `roles/run.invoker` | No public IAM binding |

A caller's root module cannot use two major versions of the same provider, so wrapping the module would pin every user to provider 6.x.

## Decision

Declare the Google resources directly in this repository. Reuse the upstream module's proven runtime choices rather than its code:

- the single upstream image, with the `proxy` component for the service and `migrations` for the one-shot job;
- `DISABLE_SCHEMA_UPDATE=true` on the service so only the job migrates;
- discrete `DATABASE_*` variables, which the image assembles into a connection URL;
- `/health/readiness` and `/health/liveliness` probes;
- configuration mounted from a Cloud Storage bucket.

## Consequences

- This repository owns its resource graph and must track upstream runtime changes itself (see `docs/upgrades.md`).
- The decision should be revisited if the upstream module adopts provider 8.x and becomes composable in a minimal shape.
- LiteLLM remains the only application gateway. Nothing here introduces a second routing layer.
