# Test status

Last updated: 2026-12-05.

## What has run

| Check | Result | Proves |
|---|---|---|
| `terraform fmt -check -recursive` | Pass | Formatting |
| `terraform validate` (root, both examples) | Pass | Syntax and provider schema (google 8.12.0) |
| `terraform test -test-directory=tests/terraform` (55 runs, mocked providers) | Pass | Input validation, profile wiring, rendered config, outputs |
| `tflint --recursive` (terraform recommended + google ruleset 0.41.0) | Pass | Lint |
| `trivy config .` | Pass with one documented ignore | Static misconfiguration scan |
| `python3 scripts/check_manifest.py` | Pass | Manifest matches schema and Terraform |
| `scripts/docs.sh --check` | Pass | Reference docs match the source |
| `python3 scripts/check_links.py`, `python3 scripts/sync_prompt.py --check` | Pass | Doc references resolve; README prompt matches its source |

Mocked tests do not verify a deployment. They never contact Google Cloud and never start LiteLLM. The live results are below.

## Live results

Three live deployments on 2026-12-05 in one sandbox project, `us-central1`, image digest `sha256:3c608333…68ed6f` (LiteLLM v1.112.2, OSS, no licence key), model `gemini-3.5-flash-lite` on the `global` Vertex AI location. Synthetic fixtures only.

- **Minimal profile:** deployed, tested, destroyed.
- **Production profile:** deployed behind the load balancer with an admin host, tested, then tested again with `restrict_egress`, `mirror_image` and `admin_iap_members` switched on.
- **Minimal profile with a customer-managed key:** a third, separate deployment.

- **Rebuild from a clean clone:** everything was destroyed and three deployments (minimal, minimal with a customer-managed key, production with all hardening options) were applied again from committed code. The customer-managed-key deployment applied in one pass and passed. The other two first stopped on the project's limit of five networks (a sandbox condition), and the retry then failed at the migration job: the retry had generated a second database password. That was a module defect; after the fix the same two deployments applied and the minimal one passed the smoke and guardrail scripts with a clean repeat plan. Everything was then destroyed again and the minimal and production examples were applied from a fresh clone of the fixed code in one uninterrupted pass each (45 and 72 resources, about 15 minutes). Minimal passed the smoke and guardrail scripts with a clean repeat plan. Production, with the egress lock-down, image mirror and admin sign-in on, passed the smoke, guardrail and edge scripts once its certificate was issued; a key was issued through the signed-in admin host, and a repeat plan showed no changes.

Each result below is from a single run. Nothing has been load-tested, The CI workflow (static checks, mocked tests, and loading the rendered config in the pinned image) passed on its first run on 2026-12-05. The live-test workflow has never run.

| ID | Test | Status | Evidence or reason |
|---|---|---|---|
| <a id="a01"></a>A01 | Fresh apply | Pass (minimal). Production: pass after one fix | Minimal: 45 resources on the first apply. Production: the first apply failed on the Cloud Armor path rule (regular expression rejected); fixed, then it completed |
| A02 | Repeat apply shows no changes | Pass (both) | Production showed a false dashboard diff; fixed, then `terraform plan` reported no changes |
| <a id="a03"></a>A03 | Native inference | Pass (both) | `tests/integration/smoke.sh`: catalogue and chat completion returned 200 |
| A04 | External inference | Not applicable | External providers are planned |
| A05 | Auth rejection | Pass (both) | Missing and invalid keys returned 401 |
| <a id="a06"></a>A06 | Management UI, keys, budgets | Partly | UI returned 200; a virtual key was issued with a budget, spend was recorded against it, and the virtual key was refused on `/key/generate`. Budget exhaustion and teams not exercised |
| <a id="a07"></a>A07 | Input block | Pass (both) | `tests/security/guardrails.sh`: prompt-injection fixture returned 400 from Model Armor |
| <a id="a08"></a>A08 | PII block or masking | Block: pass (both). Redact: not run | Synthetic PII fixture returned 400 |
| <a id="a09"></a>A09 | Output block | Not run | Needs a mock upstream that returns unsafe text |
| A10 | Guardrail failure fails closed | Pass (production), observed once | While Model Armor was unreachable (egress restricted before its private endpoint existed) every chat request returned 408 and none reached the model |
| A11 | Bypass resistance | Pass (both) | Empty guardrails list, request metadata and `litellm_metadata` did not bypass. In production, `/v1/completions`, `/v1/embeddings`, `/v1/responses`, `/key/info`, `/key/generate`, `/ui`, `/metrics` and a path suffix all returned 404 at the edge, and the service has no direct URL |
| A12 | Streaming rejected | Pass (both) | `stream: true` returned 400 |
| A13 | No secret or payload leakage | Pass for what was checked | None of the three generated secrets appeared in Terraform state or in Cloud Run logs; the virtual key and the fixture prompt text did not appear in logs. Plans and the load balancer logs not inspected |
| A14 | Scaling and limits | Not run | No load test; the Cloud Armor rate limit was not driven to its threshold |
| A15 | Resilience | Not run | |
| A16 | Upgrade and restore | Not run | The first-install migration job ran and succeeded; an upgrade between versions and a restore were not tried |
| A17 | No Agent Ping dependency | Pass (both) | The deployment ran with nothing configured for Agent Ping |
| A18 | Export isolation | Not applicable | Export is not implemented |
| A19 | Destroy | Partly | The first destroy removed the database, gateway and secrets but failed on the private services connection and the subnet. The connection is now abandoned on destroy (fixed). The subnet stays locked by Cloud Run's VPC address for a while after the service is deleted, so a second destroy is needed later; documented in `docs/upgrades.md` |
| A20 | OSS-only licence check | Pass | Model Armor blocked requests with no licence key set. This was the discovery gate |
| A21–A32 | Parity tests | Not run or not applicable | Embeddings, routing, secret detection, reversible masking, audit mode, streaming enforcement, audit export and chat are planned or excluded |
| A33–A38 | Fresh-context agent trials | Not run | Need a tagged public repository |
| A39 | Single gateway architecture | Pass by inspection | Only LiteLLM is deployed; the manifest check enforces `gateway.implementation = "litellm"` |
| A40 | Release consistency | Not applicable | Nothing is published |

### Optional hardening, production profile

| Option | Status | Evidence |
|---|---|---|
| Admin host source allowlist | Partly | Reachable from the allowed address; not tried from a disallowed one |
| `networking.admin_iap_members` | Pass for scripted access | Unauthenticated requests to the admin host were redirected to Google sign-in. A service account in the list, presenting a signed JWT in `Proxy-Authorization`, reached the UI and issued a key. The first attempt was refused with 412 because the IAP service identity did not exist; the module now creates it. A signed-in browser session was not tested |
| `networking.restrict_egress` | Pass | From a container on the same network: Model Armor resolved to the private endpoint and answered, the Vertex AI and OAuth hosts answered, and two public internet hosts timed out. Smoke and guardrail scripts passed with it on |
| `runtime.mirror_image` | Pass | The service and migration job ran the same digest from the Artifact Registry remote repository |
| `encryption.kms_key_name` | Pass (minimal) | A fresh minimal deployment with a regional key: the database, configuration bucket and all three generated secrets reported the key; smoke and guardrail scripts passed; a repeat plan showed no changes. Changing or revoking the key on an existing deployment was not tried |
| `networking.allowed_source_ranges` | Not run | |

### Found by the live runs and fixed

- Vertex AI served the tested model only from the `global` location; the examples gained `model_location`.
- Destroy failed on the private services connection; it is now abandoned on destroy.
- Cloud Armor rejected the anchored regular expression for the path allowlist; it now uses exact comparisons.
- The dashboard showed a change on every plan; its JSON now matches what the API returns.
- `max_request_size_mb` is ignored by the OSS edition and logged a warning on every request; it is now set only for Enterprise.
- With egress restricted, Model Armor's regional endpoint was unreachable through Private Google Access; the module now adds a private endpoint and DNS zone, and rolls a new revision when they change.
- The image mirror was referenced before it existed; the image path now depends on the repository.
- With `admin_iap_members` set, signed-in callers were refused with 412 because the project had no IAP service identity; the apply now creates it. Earlier runs had only checked that unauthenticated callers were turned away.
- Destroy failed on the database user ("role cannot be dropped because some objects depend on it") when Terraform reached the user before the database; earlier destroys had passed by ordering luck. The user is now removed with the instance.
- An apply that stopped after the database password was stored, and was then run again, set a different password on the database user, so the migration job could not sign in. The user now takes its password from the stored secret.

### Planning as a read-only service account

Run once against the minimal deployment with an identity holding `roles/viewer`, `roles/iam.securityReviewer` and access to the state bucket.

| Check | Result |
|---|---|
| Plan with access to the `<name>-db-password` secret | Pass, no changes |
| Plan without that access | Refused: `Error accessing secret data` |
| Read the master key | Refused |
| Plan before `cloudresourcemanager.googleapis.com` was enabled | Failed reading the enabled APIs; now a documented prerequisite |

## Running the live tests

Only in a sandbox project with an approved budget. Deploy an example, issue a virtual key (`docs/operations.md`), then:

```sh
export GATEWAY_URL="https://<gateway>"
export GATEWAY_KEY="<virtual key>"
export GATEWAY_MODEL="default"
tests/integration/smoke.sh
tests/security/guardrails.sh
```

Both scripts use synthetic fixtures only and print one line per check. Update this file with the date, the module commit, the image digest and the results.
