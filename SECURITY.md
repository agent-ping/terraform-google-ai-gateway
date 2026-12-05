# Security policy

## Reporting a vulnerability

Email **security@agentping.io**. Do not open a public issue for a suspected vulnerability.

Include what you found, how to reproduce it, and which version or commit you tested. Please use synthetic data in reports; do not send real credentials, prompts or customer data.

This is a free, community-maintained project. Reports are handled on a best-effort basis with no guaranteed response time.

## Scope

In scope: the Terraform, configuration, scripts and documentation in this repository, for example a default that exposes the gateway, a way for a client to bypass a configured guardrail, or a credential reaching state, logs or outputs.

Out of scope, report upstream instead:

- LiteLLM itself: https://github.com/BerriAI/litellm/security
- Google Cloud services: https://cloud.google.com/security/disclosure

## Supported versions

There is no released version yet. Once releases exist, fixes will go to the latest minor version.

## Dependencies

The LiteLLM image is pinned by digest and is not rebuilt or redistributed here. A new upstream release, including a security release, reaches you only when you change `runtime.image`; watch upstream advisories and follow `docs/upgrades.md`. A release of this module will not be published with a known critical vulnerability in the pinned image unless the changelog says so explicitly.

## Status

Nothing in this repository has been tested against a live deployment. See `tests/STATUS.md` and `docs/security.md` before relying on any control.
