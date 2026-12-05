# Compatibility and evidence

Last reviewed: 2026-12-05.

The minimal and production profiles were each deployed once to a sandbox project in `us-central1` on 2026-12-05. "Confirmed" means read in the named source on the review date; "Confirmed live" means observed in that sandbox deployment.

## Pinned and tested versions

| Component | Constraint | Tested with |
|---|---|---|
| Terraform | `>= 1.11.0` (ephemeral resources and write-only arguments) | 1.17.3 |
| `hashicorp/google` | `>= 8.0.0, < 9.0.0` | 8.12.0 |
| `hashicorp/random` | `>= 3.7.0, < 4.0.0` | 3.9.1 |
| LiteLLM image | `ghcr.io/berriai/litellm@sha256:3c608333c550304e7fbfa2bcfc0cb9d6a901bba99d9b797d0ea1e3dcb268ed6f` | Ran in the sandbox, both profiles |
| LiteLLM release | `v1.112.2` (the tag that digest was resolved from on 2026-12-05) | Ran in the sandbox, minimal profile |
| Cloud SQL | PostgreSQL 16 | Ran in the sandbox, minimal profile |
| tflint / ruleset-google | 0.66.0 / 0.41.0 | Static checks only |
| trivy | 0.77.0 | Static checks only |

The digest is the multi-architecture image index returned by the ghcr.io registry API for the `v1.112.2` tag. Upstream signs images with keyless cosign. The signature on this digest was verified on 2026-12-05 with cosign v3.1.6, using the command below; the image itself has still not been run. To repeat the check:

```sh
cosign verify ghcr.io/berriai/litellm@sha256:3c608333c550304e7fbfa2bcfc0cb9d6a901bba99d9b797d0ea1e3dcb268ed6f \
  --certificate-identity "https://github.com/BerriAI/project-releaser/.github/workflows/release.yml@refs/heads/main" \
  --certificate-oidc-issuer "https://token.actions.githubusercontent.com"
```

The certificate identity is quoted from the upstream image security page. Both it and the GitHub Actions issuer matched the signing certificate.

## Supported surface

| Area | Supported in this release |
|---|---|
| Endpoints | `/v1/chat/completions` (non-streaming), `/v1/models` |
| Model providers | Vertex AI, authenticated as the gateway service account |
| Regions | Any region where Cloud Run, Cloud SQL, your model and Model Armor are all available. Check the [Model Armor locations page](https://docs.cloud.google.com/model-armor/locations) before choosing. `security.location` overrides the Model Armor location if it must differ. |
| Editions | OSS (default). Enterprise with a customer-supplied licence is wired but untested. |

## Evidence log

| Finding | Status | Source |
|---|---|---|
| Latest stable LiteLLM release is v1.112.2; version tags are immutable; digest pinning recommended | Confirmed | https://github.com/BerriAI/litellm/releases, https://docs.litellm.ai/docs/proxy/docker_image_security |
| One image; first argument selects `proxy`, `gateway`, `backend`, `ui`, `migrations`; runs as UID 65532 | Confirmed in source | `litellm/deploy/docker/docker-entrypoint.sh` and `Dockerfile` at v1.112.2 |
| `proxy` assembles `DATABASE_URL` from `DATABASE_HOST`, `_PORT`, `_USER`, `_PASSWORD`, `_NAME` | Confirmed in source | same entrypoint |
| `migrations` runs `prisma migrate deploy` and exits; `DISABLE_SCHEMA_UPDATE=true` stops start-up migration | Confirmed | https://docs.litellm.ai/docs/proxy/prod, entrypoint source |
| Model Armor adapter is outside `enterprise/`, has no licence check, fails closed by default | Confirmed in source | `litellm/proxy/guardrails/guardrail_hooks/model_armor/model_armor.py` at v1.112.2 |
| `default_on` guardrails cannot be disabled from the request body; admin-set key or team metadata can | Confirmed in source | `litellm/integrations/custom_guardrail.py` (`should_run_guardrail`) at v1.112.2 |
| Custom guardrail classes load from a `.py` file beside `config.yaml` | Confirmed in source | `litellm/proxy/types_utils/utils.py` (`get_instance_fn`) at v1.112.2 |
| Route controls and Secret Manager key store need an Enterprise licence | Confirmed in docs | https://docs.litellm.ai/docs/proxy/public_routes, https://docs.litellm.ai/docs/secret_managers/google_secret_manager |
| `google_model_armor_template` is in the GA provider; filter blocks match the module | Confirmed in provider 8.12.0 schema | `terraform providers schema` |
| `password_wo` and `secret_data_wo` exist | Confirmed in provider 8.12.0 schema | `terraform providers schema` |
| Cloud Run can pull public ghcr.io images directly | Confirmed in docs | https://docs.cloud.google.com/run/docs/deploying |
| `internal-and-cloud-load-balancing` ingress blocks direct `run.app` access | Confirmed in docs | https://docs.cloud.google.com/run/docs/securing/ingress |
| The OSS build calls Model Armor and blocks, end to end, with no licence key | Confirmed live | `tests/security/guardrails.sh`: prompt-injection and PII fixtures returned 400 "Content blocked by Model Armor" |
| The policy hook loads from a Cloud Storage mount and rejects `stream: true` | Confirmed live | `tests/integration/smoke.sh`, A12 |
| `max_request_size_mb` is not enforced by the OSS build | Confirmed live | The OSS proxy logged "this is an enterprise only feature" on each request. The module now sets it only for the Enterprise edition |
| Redaction through Sensitive Data Protection templates, including the service-agent grants | **Not verified** | Needs a live project |
| Prisma connects to Cloud SQL with `ENCRYPTED_ONLY` and no explicit `sslmode` | Confirmed live | The migration job completed and virtual keys and spend were stored |
| "Content blocked by Model Armor" appears in Cloud Logging for each block | Confirmed live | 11 log entries for 11 blocked requests |
| "Model Armor pre-call error" appears in Cloud Logging when Model Armor cannot be reached | Confirmed live | Logged for each request while the endpoint was unreachable |
| "Model Armor API error" appears in Cloud Logging | **Not verified** | That error did not occur |
| Private Google Access does not reach `*.rep.googleapis.com`; Model Armor needs a Private Service Connect regional endpoint | Confirmed live and in docs | https://docs.cloud.google.com/vpc/docs/private-google-access; observed timeouts until the endpoint was added |
| Some Gemini models are served only from the `global` Vertex AI location | Confirmed live | In a new project, `gemini-2.5-flash-lite` returned 404 in `us-central1` and on `global`; `gemini-3.5-flash-lite` worked on `global` only |
| Model Armor and other prices | **Not verified** | Pricing pages were not readable during research |

## Upstream differences worth knowing

- The official module `BerriAI/litellm/google` pins provider 6.x and always deploys a larger topology; see `docs/adr/0001-direct-composition.md`.
- Upstream splits the proxy into gateway, backend and UI services. This module runs the single-process `proxy` component, which upstream documents as the default.
