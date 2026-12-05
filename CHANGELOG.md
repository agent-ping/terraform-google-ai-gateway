# Changelog

All notable changes to this project are documented here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses [Semantic Versioning](https://semver.org/).

## [0.1.0] - 2026-12-05

First release. Both profiles were deployed and tested end to end in a sandbox project; results are in `tests/STATUS.md`.

### Added

- Root module that deploys upstream LiteLLM (pinned by digest to v1.112.2) on Cloud Run with Vertex AI models.
- Model Armor guardrails on chat completions: input and output inspection, fail closed, with sensitive data set to block or redact.
- Policy hook that rejects streamed requests.
- `minimal` and `production` profiles with examples. Production adds a global HTTPS load balancer, a Cloud Armor path allowlist and rate limit, a separate source-restricted admin host, warm instances and a protected database.
- Cloud SQL PostgreSQL on a private address, with schema migrations run by a one-shot Cloud Run job.
- Generated credentials written to Secret Manager through write-only arguments, so they never enter Terraform state.
- Reuse inputs for an existing network, database, secrets and Model Armor template.
- Alert policies, optional dashboard, and log-based guardrail metrics.
- Agent-facing contract: `AGENTS.md`, `deployment-manifest.json` with a JSON Schema, and a drift check.
- Mocked test suite (42 runs), lint and static scan configuration, CI workflow.
- Copyable agent deployment prompt (`docs/agent-prompt.md`, also in the README).
- List-price cost estimates for `us-central1` (`docs/costs.md`).

### Known limitations

- Test results for every capability are in `tests/STATUS.md`.
- Not supported: streaming, audit-only enforcement, embeddings, external providers, fallbacks, Redis, private ingress, multi-region, the Agent Ping export.
- Cost figures are list-price estimates for one region, not measured bills.
