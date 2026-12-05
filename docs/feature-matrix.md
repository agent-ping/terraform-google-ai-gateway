# Feature matrix

Last reviewed: 2026-12-05. Module 0.1.0 (preview), LiteLLM v1.112.2, Google Cloud.

Status values:

- **preview**: implemented in this module and checked statically. Many preview capabilities passed a single live test on 2026-12-05 (see `tests/STATUS.md`).
- **planned**: not implemented.
- **unsupported**: deliberately rejected or blocked in this release.
- **excluded**: out of scope for this project.
- **verified** is reserved for capabilities with passing live tests. **Nothing is marked verified yet**: each live result comes from one run with synthetic traffic, and the tests have not run in CI.

"Edition" says what LiteLLM needs: OSS, or a customer-supplied Enterprise licence. Enterprise has not been tested with this module.

## Gateway

| Capability | Status | Edition | Profiles | Notes | Test |
|---|---|---|---|---|---|
| Chat completions, non-streaming | preview | OSS | Both | Vertex AI models | A03 |
| Model catalogue (`/v1/models`) | preview | OSS | Both | | A03 |
| Model aliases | preview | OSS | Both | One alias per entry in `models` | A03 |
| Vertex AI authentication by service account | preview | OSS | Both | No API keys | A03 |
| Virtual keys, budgets, teams | preview | OSS | Both, not stateless | Upstream behaviour; some per-model and granular controls are Enterprise | A06, A23 |
| Admin UI | preview | OSS | Both | Production: separate source-restricted host only | A06 |
| Streaming | unsupported | — | — | `stream: true` is rejected | A12 |
| Embeddings | planned | — | — | Required before 1.0 | A21 |
| External model providers | planned | — | — | | A04 |
| Fallbacks, retries beyond one, load balancing | planned | — | — | One retry is configured; no fallback model | A11 |
| Conditional and cost-based routing | planned | — | — | Upstream features, some Enterprise or paid | A22 |
| Responses API, tool calling, MCP, files, audio, images, batch | unsupported | — | — | Blocked at the edge in production; unprotected in minimal | — |
| Redis for distributed limits and cache | planned | — | — | | A14 |

## Security

| Capability | Status | Edition | Profiles | Notes | Test |
|---|---|---|---|---|---|
| Prompt-attack detection on input | preview | OSS | Both | Model Armor | A07 |
| Content safety filters on input and output | preview | OSS | Both | Model Armor responsible AI filters | A07, A09 |
| Malicious URL detection | preview | OSS | Both | Model Armor | A07 |
| Sensitive data: block | preview | OSS | Both | Model Armor basic Sensitive Data Protection | A08 |
| Sensitive data: redact | preview | OSS | Both | Needs Sensitive Data Protection templates; least-tested path | A08 |
| Sensitive data: detect only | unsupported | — | — | Needs audit-only mode | A26 |
| Fail closed on guardrail error | preview | OSS | Both | Not configurable | A10 |
| Audit-only enforcement | planned | — | — | | A26 |
| Client cannot disable guardrails | preview | OSS | Both | Confirmed in source; administrators can exempt keys | A11 |
| Path allowlist at the edge | preview | — | Production | Cloud Armor | A11 |
| Rate limiting per source address | preview | — | Production | Cloud Armor | A14 |
| Per-key or per-team guardrail policy | excluded from OSS | Enterprise | — | Upstream Enterprise feature | — |
| Custom keyword and regex rules | planned | — | — | | — |
| Credential and secret detection | planned | — | — | | A24 |
| Reversible masking | planned | — | — | | A25 |
| Streaming output moderation | planned | — | — | | A29 |

## Operations

| Capability | Status | Edition | Profiles | Notes | Test |
|---|---|---|---|---|---|
| One-shot schema migrations | preview | OSS | Both, not stateless | Cloud Run job | A16 |
| Credentials kept out of Terraform state | preview | — | Both | Write-only arguments | A13 |
| Reuse of network, database, secrets, template | preview | — | Both | | A34 |
| Outbound traffic restricted to the VPC | preview | — | Both, not stateless | Optional, `networking.restrict_egress` | — |
| Identity-Aware Proxy on the admin host | preview | — | Production | Optional, `networking.admin_iap_members` | — |
| Customer-managed encryption key | preview | — | Both | Optional, `encryption.kms_key_name` | — |
| Image mirror in Artifact Registry | preview | — | Both | Optional, `runtime.mirror_image` | — |
| VPC Service Controls perimeter | excluded | — | — | Organisation-owned; see `docs/security.md` | — |
| Alerts for errors, saturation, guardrail failures | preview | — | Both | | — |
| Dashboard | preview | — | Both | Optional | — |
| Guardrail block and error metrics | preview | — | Both | Log-based; strings unconfirmed in live logs | — |
| Cost and token metrics, trace correlation | planned | — | — | Upstream spend logs are available in the UI | A27 |
| Admin audit logs, SIEM export | excluded from OSS | Enterprise | — | Upstream Enterprise feature | A31 |
| SSO, SCIM | excluded from OSS | Enterprise | — | Upstream: SSO free up to five users | — |
| Private ingress | planned | — | — | | — |
| High availability database, multi-region | planned | — | — | `availability_type = "REGIONAL"` can be set but is untested | A15 |
| Agent Ping telemetry export | planned | — | — | Off; no dependency on Agent Ping | A17, A18 |

## Not part of this project

A hosted gateway, a custom proxy, a custom detection engine, a management UI of its own, end-user chat, billing, seats, uptime or support commitments, and compliance certification.
