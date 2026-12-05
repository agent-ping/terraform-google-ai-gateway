# Architecture

One application gateway, upstream LiteLLM, on Cloud Run. Google services provide compute, guardrail inspection, model inference, storage and ingress. Everything runs in your project; nothing is hosted by this project's authors.

```mermaid
flowchart TB
    C[Applications and AI agents]
    subgraph P[Your Google Cloud project]
      LB[HTTPS load balancer + Cloud Armor<br/>production profile only]
      G[Cloud Run: LiteLLM proxy and admin UI]
      MA[Model Armor template]
      DB[(Cloud SQL PostgreSQL<br/>private IP)]
      SM[Secret Manager]
      CS[(Cloud Storage: config.yaml + policy hook)]
      J[Cloud Run job: migrations]
      V[Vertex AI models]
      L[Cloud Logging and Monitoring]
    end
    C -->|HTTPS, LiteLLM key| LB --> G
    C -.->|minimal profile: direct run.app URL| G
    G <-->|sanitize prompt / response| MA
    G --> V
    G <--> DB
    SM -->|env at start-up| G
    CS -->|read-only mount| G
    J --> DB
    G --> L
```

## Request flow

1. The client sends an OpenAI-compatible request with a LiteLLM key.
2. Production only: Cloud Armor denies any path outside the inference allowlist (404), applies the optional source-range allowlist, and rate limits per source address.
3. LiteLLM authenticates the key (and, with a database, applies budgets and model access).
4. The policy hook rejects `stream: true`.
5. LiteLLM sends the prompt to Model Armor (`sanitizeUserPrompt`). A finding, or any error, ends the request with a 400 or 500 and no model call.
6. LiteLLM calls the Vertex AI model as the gateway service account.
7. LiteLLM sends the response to Model Armor (`sanitizeModelResponse`). A finding or error means the response is not returned.
8. The response goes back to the client; metadata is logged.

Model Armor is an inspection API that LiteLLM calls. It is not a network proxy in front of the model.

## Trust boundaries

| Boundary | Control |
|---|---|
| Internet → gateway | TLS; LiteLLM keys; in production, Cloud Armor and load-balancer-only ingress with the `run.app` URL disabled |
| Clients → admin functions | Production: admin paths are unreachable unless an admin host with a source-range allowlist is configured. Minimal: reachable on the service URL, protected by the master key only |
| Gateway → Google APIs | One service account with `aiplatform.user`, `modelarmor.user`, read access to its own secrets and config bucket |
| Gateway → database | Private IP inside the VPC, TLS required, password from Secret Manager |
| Operators → configuration | Whoever can write the config bucket can change gateway behaviour and run code in it |
| Operators → state | State holds resource IDs and the rendered config, not credentials |

## Where data goes

| Data | Destination | Notes |
|---|---|---|
| Prompts and responses | Model Armor in `security.location` (defaults to `region`) | For inspection |
| Prompts and responses | Vertex AI in each model's `location` (defaults to `region`) | Model terms and processing location are the model's |
| Sensitive-data findings | Sensitive Data Protection, same location | Only with `pii = "redact"` |
| Keys, budgets, spend metadata | Cloud SQL in `region` | Not with `stateless` |
| Request metadata | Cloud Logging in your project | Message bodies are not logged (`turn_off_message_logging`) |
| Anything to Agent Ping | Nowhere | The export is not implemented and is off |

Deploying in your own project does not by itself guarantee data residency or compliance. Model and guardrail services process data under their own terms.

## Who owns what

| Layer | Runs on | You are responsible for |
|---|---|---|
| Container runtime | Cloud Run | Image choice and upgrades, scaling bounds |
| Routing, keys, budgets, guardrail orchestration | LiteLLM, operated by you | Configuration, upgrades, vulnerabilities, availability |
| Guardrail engine | Model Armor | Policy choice, quota, tuning, coverage |
| Model inference | Vertex AI | Model access, quota, terms |
| Database | Cloud SQL | Sizing, backups, restore testing |
| Ingress | Load balancer, Cloud Armor | Exposure, allowlists, DNS |
| Terraform | This repository | Reviewing, applying, owning state |

## Failure modes

| Failure | Behaviour |
|---|---|
| Model Armor error, timeout, quota or permission failure | Request denied (fail closed) |
| Model Armor finding | Request or response blocked with a 400 |
| Vertex AI error | Error returned after one retry; no fallback model |
| Database unreachable | Readiness fails; key-authenticated requests fail |
| Secret missing or unreadable | Revision fails to start; the previous revision keeps serving |
| Migration job fails | `terraform apply` stops before the new revision is created |
| Region outage | Gateway unavailable; there is no multi-region failover |

## Resource names

Every resource starts with the `name` input (default `ai-gateway`), so a deployment is easy to find and two gateways can share a project. With the default:

| Resource | Name |
|---|---|
| Cloud Run service | `ai-gateway` |
| Migration job | `ai-gateway-migrations` |
| Runtime service account | `ai-gateway-sa` |
| Cloud SQL instance | `ai-gateway-db-<4 hex>` (the suffix lets a re-create succeed while Google reserves the old name) |
| Secrets | `ai-gateway-master-key`, `ai-gateway-salt-key`, `ai-gateway-db-password` |
| Configuration bucket | `<project>-ai-gateway-config` |
| Network and subnet | `ai-gateway-vpc`, `ai-gateway-subnet` |
| Private services range | `ai-gateway-private-services-range` |
| Model Armor template | `ai-gateway-guardrail` |
| Load balancer address | `ai-gateway-lb-ip` |
| Certificate | `ai-gateway-cert-<8 hex of the host names>` |
| TLS policy | `ai-gateway-tls-policy` |
| Backends | `ai-gateway-inference-backend`, `ai-gateway-admin-backend`, on `ai-gateway-serverless-neg` |
| Cloud Armor policies | `ai-gateway-inference-policy`, `ai-gateway-admin-policy` |
| HTTPS path | `ai-gateway-https-urlmap`, `ai-gateway-https-proxy`, `ai-gateway-https-rule` |
| HTTP redirect | `ai-gateway-http-redirect-urlmap`, `ai-gateway-http-redirect-proxy`, `ai-gateway-http-redirect-rule` |
| Image mirror (optional) | `ai-gateway-image-mirror` |
| Private Model Armor endpoint (optional) | `ai-gateway-model-armor-endpoint`, `ai-gateway-model-armor-endpoint-ip`, `ai-gateway-model-armor-dns` |
| Log metrics | `ai-gateway/guardrail_blocks`, `ai-gateway/guardrail_errors` |
| Alerts and dashboard | Display names start with `ai-gateway:` |

All resources that accept labels also carry `managed-by = terraform` and `module = ai-gateway`, plus your own `labels`.
