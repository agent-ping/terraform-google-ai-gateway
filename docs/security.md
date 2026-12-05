# Security

**Status: preview.** The controls below are configured by the module and checked with mocked plans. None has been tested against a live deployment. Do not rely on them for regulated or sensitive workloads until you have run the acceptance tests in `tests/` in your own environment.

Guardrails reduce risk. They do not detect every prompt attack, sensitive value or unsafe output.

## Threat model

In scope:

- unauthenticated or unauthorised use of the gateway;
- prompt attacks, unsafe content, malicious links and sensitive data passing through chat completions;
- clients trying to switch guardrails off or reach unprotected endpoints;
- credentials leaking through Terraform state, plans, outputs, images or logs;
- direct access to the service that bypasses the load balancer.

Out of scope:

- applications that call model providers directly with their own credentials;
- a malicious administrator or anyone holding the master key;
- compromise of the upstream LiteLLM image or of Google services;
- content in formats the guardrail does not inspect.

## Controls

| Control | How | Profile |
|---|---|---|
| Input inspection before inference | Model Armor `pre_call`, `default_on` | Both |
| Output inspection before release | Model Armor `post_call`, `default_on` | Both |
| Fail closed | `fail_on_error: true`; no input lets you change it | Both |
| No streaming | Policy hook rejects `stream: true` | Both |
| Path allowlist | Cloud Armor denies everything except `/v1/chat/completions`, `/chat/completions`, `/v1/models`, `/models`, `/health/liveliness` | Production |
| No direct service access | Cloud Run ingress limited to the load balancer; `run.app` URL disabled | Production |
| Admin isolation | Separate host, source-range allowlist, default deny. Without `admin_domain` the UI and management API are unreachable from the internet | Production |
| Rate limiting | Cloud Armor, per source address | Production |
| TLS | Managed certificate, TLS 1.2 minimum, HTTP redirects to HTTPS | Production |
| Private database | No public IP, TLS required | Both (unless stateless) |
| Credentials outside state | Ephemeral values and write-only arguments | Both |
| Least-privilege runtime identity | One service account, four narrow grants | Both |
| No payload logging | `turn_off_message_logging`; `log_payloads = true` is rejected | Both |

## What is not enforced

- **Minimal profile bypass surface.** With direct ingress every LiteLLM route is reachable on the service URL. Endpoints other than chat completions are not covered by the guardrail tests, and the adapter passes requests that contain no chat messages. Use the minimal profile for evaluation only.
- **Administrative opt-out.** LiteLLM lets an administrator exempt a key or team from default guardrails through key or team metadata. A client cannot do this from a request, but anyone with the master key can create such a key. Treat the master key as the security boundary: use it only for administration and give clients virtual keys.
- **Streaming, tool calls, files, images, embeddings, Responses API, MCP.** Not supported. In production they are blocked at the edge; in minimal they are reachable and unprotected.
- **System messages and tool results.** Whether the adapter inspects every message role has not been tested. Assume only user and assistant text is covered.
- **Audit-only mode.** Not available; enforcement always blocks.
- **Per-key guardrail policy, route controls, admin audit logs, SSO beyond five users.** These are LiteLLM Enterprise features.
- **Customer-managed encryption keys by default.** Storage, secrets and the database use Google-managed keys unless you set `encryption.kms_key_name`.
- **Outbound traffic by default.** The gateway can reach the internet unless you set `networking.restrict_egress`.
- **Identity on the admin host by default.** It is protected by source range and the master key unless you set `networking.admin_iap_members`.
- **A service perimeter.** VPC Service Controls is not configured by this module.

## Fail-closed semantics

A request is denied when Model Armor returns a finding, returns an error, times out, or cannot be authenticated. Error details from Model Armor are sanitised before they reach the client (`sanitize_error_detail`). Blocks return HTTP 400; guardrail failures surface as errors. The exact status codes and bodies have not been captured from a live run.

## Secrets

| Secret | Where it lives | In state? |
|---|---|---|
| LiteLLM master key | Secret Manager, `<name>-master-key` | No |
| LiteLLM salt key | Secret Manager, `<name>-salt-key` | No |
| Database password | Secret Manager, `<name>-db-password`, and Cloud SQL | No |
| Enterprise licence | A secret you create | No |

State still deserves protection: it lists your resources and contains the rendered configuration. Keep it in a versioned bucket with restricted access, and do not commit plan files.

The module's outputs are references (`master_key_secret_id`), never values.

The database password is the only secret Terraform reads back: the database user is set from the stored value, so the two cannot differ after an apply that stopped part-way. The read is ephemeral and is not written to state or the plan.

## Configuration bucket

`config.yaml` and `gateway_policy.py` are mounted read-only from a Cloud Storage bucket with public access prevention. The policy hook is Python that the gateway imports at start-up. Grant write access to that bucket as carefully as you would grant deploy access to the service.

## Ingress and egress

- Production ingress is the global load balancer only. The Cloud Run invoker IAM check is disabled (`invoker_iam_disabled`) because callers authenticate with LiteLLM keys, not Google identities. An organisation policy that requires invoker IAM will block this; see `docs/permissions.md`.
- By default, egress to private ranges goes through the VPC (the database) and everything else leaves directly, so the container can reach the internet. Egress to Vertex AI and Model Armor uses Google's public API endpoints.

## Optional hardening

Each of these is off by default. Check `tests/STATUS.md` for which have been exercised live.

### Restrict callers by source range

`networking.allowed_source_ranges` limits the inference host to the listed ranges in Cloud Armor; everything else gets 403. It needs load balancer ingress.

### Identity-Aware Proxy on the admin host

`networking.admin_iap_members` turns on Identity-Aware Proxy for the admin backend and grants the listed IAM members `roles/iap.httpsResourceAccessor`. The source-range allowlist still applies, so a caller must come from an allowed range and sign in with an allowed Google identity, and then still needs the master key.

- It uses the Google-managed OAuth client, which suits members of your own organisation. External users need your own OAuth consent screen and client, which this module does not configure.
- The apply creates the IAP service identity in the project with `gcloud beta services identity create --service=iap.googleapis.com`, so the machine running Terraform needs the gcloud beta commands. Without that identity IAP refuses signed-in callers with HTTP 412.
- Scripts that call the management API through IAP send an IAP credential in `Proxy-Authorization` and keep the LiteLLM key in `Authorization`. Tested once with a service account listed in `admin_iap_members`: a JWT signed for that account with the audience `https://<admin host>/*` was accepted, and a key was issued through the admin host.

### Block outbound internet access

`networking.restrict_egress = true` sends all outbound traffic from the gateway and the migration job through the VPC. The subnet has Private Google Access, so the standard Google API hosts stay reachable; with no NAT gateway on the network, nothing else is. Model Armor only has regional endpoints, which Private Google Access does not reach, so the module also creates a Private Service Connect endpoint for it and a private DNS zone that points its host name at that endpoint. Model Armor must be in the same region as the gateway.

- If you supply your own network and it has Cloud NAT, the gateway can still reach the internet through it. Remove the NAT for this subnet or add an egress firewall rule.
- LiteLLM is told to use the price list bundled in the image, because it cannot download the current one.
- The image is pulled by Cloud Run itself, not through your VPC, so this does not affect image pulls.

### Customer-managed encryption key

`encryption.kms_key_name` takes a Cloud KMS key in the same region. It encrypts the database, the generated secrets (which become regional), the configuration bucket and the image mirror.

- The module does not create the key or grant access to it. Before the apply, grant `roles/cloudkms.cryptoKeyEncrypterDecrypter` on the key to the Cloud SQL, Secret Manager and Cloud Storage service agents of the gateway project, and to the Artifact Registry service agent if you use the mirror. `gcloud beta services identity create --service=<api>` creates an agent that does not exist yet.
- Set it at first deployment. Changing it later replaces the database and the generated secrets, which loses keys, spend history and stored provider credentials.
- Disabling or destroying the key makes the gateway and its data unreadable. That is the point, and also the risk.

### Image mirror

`runtime.mirror_image = true` creates an Artifact Registry remote repository for ghcr.io and runs the same digest from it. Starts no longer depend on ghcr.io being reachable once the image is cached, and the bytes are held in your project.

### Service perimeter (not provided)

VPC Service Controls can put the gateway project inside a perimeter so its Google APIs are only usable from inside. This module does not create perimeters: they are owned at organisation level, need organisation roles, and a wrong one breaks other projects and the Terraform run itself. If you add one, start in dry-run mode, allow the identity that runs Terraform, and combine it with `networking.restrict_egress`. Whether Model Armor and the `global` Vertex AI location behave inside a perimeter has not been tested here.

## Tuning and false positives

`security.confidence_level` sets the threshold for prompt-attack and content filters (`LOW_AND_ABOVE` blocks the most, `HIGH` the least). `security.pii_info_types` chooses what redaction replaces. Test changes with synthetic prompts before applying them to real traffic; `tests/security/guardrails.sh` is a starting point.

## Reporting a vulnerability

See `SECURITY.md`.
