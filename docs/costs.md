# Costs

Prices read: 2026-12-05. Region: `us-central1`. Currency: USD.

**These are estimates from list prices, not measured bills.** No deployment has been run, so the usage figures (instance time, log volume, data processed) are assumptions, stated below. Free tiers, committed-use discounts, taxes and negotiated rates are left out. Model inference is listed separately and is not in any total. Check current prices for your region before relying on a number.

There is no charge from this project. You pay Google directly, and the LiteLLM vendor if you buy an Enterprise licence.

## Summary

Gateway cost per month, excluding model inference:

| Requests per month | Minimal | Production |
|---|---|---|
| Idle (fixed baseline) | about $10 | about $249 |
| 100,000 | about $31 | about $263 |
| 1,000,000 | about $228 | about $381 |
| 10,000,000 | not sized (see below) | about $1,567 |

The guardrail is the main variable cost: at the assumed request size, Model Armor is $130 per million requests.

## Why us-central1

Google's price pages show `us-central1` by default, and those are the figures that could be read and checked. Other regions cost more for some services. In particular `europe-west2` is in Cloud Run's higher-priced tier 2, and Cloud SQL prices vary by region. Re-price for your region using the pages linked below.

## Assumptions

| Assumption | Value |
|---|---|
| Hours per month | 730 |
| Average request | 1,000 prompt tokens and 300 response tokens |
| Tokens inspected by Model Armor | Prompt and response, 1,300 per request |
| Request duration | 3 seconds, almost all spent waiting for the model |
| Data through the load balancer | 8 KiB per request, in and out combined |
| Log volume | 2 KiB per request across Cloud Run, load balancer and application logs |
| Cloud Run instance | 1 vCPU, 2 GiB (module default) |
| Minimal compute | Request-based billing; worst case of no overlapping requests |
| Production compute | Two warm instances on instance-based billing, enough for the listed volumes |
| Database storage | 10 GiB SSD; backup storage not included |
| Admin host | Configured (two Cloud Armor policies) |

Token counts, duration and log volume are guesses until a workload is measured. The production assumption that two instances are enough has not been load-tested; each extra instance adds about $58 a month.

## Unit prices used

| Item | List price | Source |
|---|---|---|
| Cloud Run, request-based: CPU while handling requests | $0.000024 per vCPU-second | https://cloud.google.com/run/pricing |
| Cloud Run, request-based: memory | $0.0000025 per GiB-second | same |
| Cloud Run, request-based: requests | $0.40 per million | same |
| Cloud Run, instance-based: CPU | $0.000018 per vCPU-second | same |
| Cloud Run, instance-based: memory | $0.000002 per GiB-second | same |
| Cloud SQL Enterprise, `db-f1-micro` | $0.0105 per hour | https://cloud.google.com/sql/pricing |
| Cloud SQL Enterprise, vCPU | $0.0413 per hour | same |
| Cloud SQL Enterprise, memory | $0.007 per GiB-hour | same |
| Cloud SQL SSD storage | $0.000232877 per GiB-hour | same |
| Load balancer, first five forwarding rules | $0.025 per hour | https://cloud.google.com/load-balancing/pricing |
| Load balancer, data processed | $0.008 per GiB, each direction | same |
| Cloud Armor Standard, security policy | $0.006849315 per hour (about $5 a month) | https://cloud.google.com/armor/pricing |
| Cloud Armor Standard, rule | $0.001369863 per hour (about $1 a month) | same |
| Cloud Armor Standard, requests (global policy) | $0.75 per million | same |
| Model Armor | $0.10 per million tokens after the first 2 million each month | https://cloud.google.com/security/products/model-armor |
| Secret Manager, active secret version | $0.000082192 per hour after the first six | https://cloud.google.com/secret-manager/pricing |
| Cloud Logging ingestion | $0.50 per GiB after the first 50 GiB per project | https://cloud.google.com/stackdriver/pricing |

Regional high availability doubles the Cloud SQL vCPU, memory and storage rates.

## Fixed baseline

| Component | Minimal | Production |
|---|---|---|
| Cloud Run | $0 (scales to zero) | $115.63 (2 warm instances) |
| Cloud SQL instance | $7.67 (`db-f1-micro`) | $98.62 (`db-custom-2-7680`, zonal) |
| Cloud SQL storage, 10 GiB | $1.70 | $1.70 |
| Load balancer forwarding rules | none | $18.25 |
| Cloud Armor policies and rules | none | $15.00 (2 policies, 5 rules) |
| Secret Manager, 3 secrets | $0.18 | $0.18 |
| **Total per month** | **$9.55** | **$249.38** |

Without an admin host, production has one policy and three rules: $8.00 instead of $15.00, for a baseline of $242.38. Default rules are counted as billable rules, which may overstate the figure slightly.

## Variable cost

| Component | Per 100,000 | Per 1,000,000 | Per 10,000,000 |
|---|---|---|---|
| Model Armor | $13.00 | $130.00 | $1,300.00 |
| Cloud Armor requests (production) | $0.08 | $0.75 | $7.50 |
| Load balancer data (production) | $0.01 | $0.06 | $0.61 |
| Logging | $0.10 | $0.95 | $9.54 |
| Cloud Run, request-based (minimal) | $8.74 | $87.40 | not sized |
| **Production total** | **$13.18** | **$131.76** | **$1,317.65** |
| **Minimal total** | **$21.84** | **$218.35** | not sized |

The minimal profile is capped at two instances and is meant for evaluation. Ten million requests a month is outside what it is sized for, so no figure is given. Its Cloud Run cost is a worst case: concurrent requests share an instance and cost less.

## Not estimated

| Item | Why |
|---|---|
| Model inference | Depends entirely on the model; usually the largest cost. See https://cloud.google.com/vertex-ai/generative-ai/pricing |
| Sensitive Data Protection | Only with `pii = "redact"`; price not read. See https://cloud.google.com/sensitive-data-protection/pricing |
| Internet data transfer out | Price not read; small for text responses |
| Cloud SQL backups | Depends on data volume |
| Migration job | Seconds of Cloud Run job time per upgrade |
| Cloud Storage | Two small objects |
| Alerting policies | The pricing page lists a per-policy charge with an effective date of 1 September 2027 |
| Free tiers | Deliberately excluded; your bill may be lower |

## What drives the total

1. **Model inference** usually dominates and is independent of this module.
2. **Model Armor scales with tokens**, prompt and response together, so it tracks inference volume. It is most of the gateway's variable cost.
3. **The database runs all the time**, including in the minimal profile. `persistence.stateless = true` removes it, along with virtual keys and budgets.
4. **Production keeps two instances warm.** That is nearly half the production baseline. Lowering `runtime.min_instances` trades cost for cold starts.
5. **Regional availability** for Cloud SQL doubles the database cost.

## Limits that bound spend

- `runtime.max_instances` caps Cloud Run scale (2 minimal, 10 production).
- `networking.rate_limit_per_minute` caps requests per source address in production.
- LiteLLM budgets per key and team are hard limits on model spend, checked per request; concurrent in-flight requests can overshoot a budget slightly.
- Google Cloud budget alerts notify you. They do not stop spending.

## Licence

The OSS edition needs no licence. A LiteLLM Enterprise licence, for features such as SSO beyond five users, admin audit logs or per-key guardrail policy, is bought from the LiteLLM vendor and is not included or resold here.
