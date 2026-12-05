# Operations

Commands assume you are in the example directory you deployed from and have the gcloud CLI authenticated for the project.

## Issue a client key

Clients should never hold the master key. Use it once to create virtual keys.

The management API is on the admin host in production (`admin_url` without `/ui`) and on the service URL in the minimal profile.

```sh
ADMIN_BASE="https://<admin-host-or-service-url>"
MASTER_KEY="$(gcloud secrets versions access latest --secret "$(terraform output -raw master_key_secret_id)")"

curl -sS "$ADMIN_BASE/key/generate" \
  -H "Authorization: Bearer $MASTER_KEY" \
  -H "Content-Type: application/json" \
  -d '{"models": ["default"], "max_budget": 10, "duration": "30d"}'

unset MASTER_KEY
```

The command substitution keeps the key out of your shell history. The response contains the new virtual key; hand it to the client through your normal secret channel.

In production without an `admin_domain`, the management API is not reachable from the internet. Either configure an admin host with a source-range allowlist, or accept that keys cannot be issued remotely.

With `persistence.stateless = true` there are no virtual keys; the master key is the only credential.

## Call the gateway

```sh
curl -sS "$(terraform output -raw openai_base_url)/chat/completions" \
  -H "Authorization: Bearer $GATEWAY_KEY" \
  -H "Content-Type: application/json" \
  -d '{"model": "default", "messages": [{"role": "user", "content": "Say hello."}]}'
```

`stream: true` is rejected with a 400.

## Admin UI

Open the `admin_url` output and sign in with the master key. In production this works only from the ranges in `networking.admin_source_ranges`.

## Rotate credentials

Increase `persistence.credentials_version` and apply. The module writes a new master key and database password and rolls a new revision. Existing virtual keys keep working; anything that used the old master key must be updated.

The salt key is not rotated: changing it makes provider credentials stored in the database unreadable.

Secrets you supplied yourself are rotated by adding a secret version and deploying a new revision (for example by re-applying after a config change).

## Logs and retention

Request metadata goes to Cloud Logging in your project. The module does not change your log buckets or retention, because those are project-wide settings. To keep gateway logs for a specific period, create a log bucket with that retention and a sink filtered on:

```
resource.type="cloud_run_revision" AND resource.labels.service_name="<name>"
```

Message bodies are not logged. Guardrail block and error counts are available as log-based metrics named `<name>/guardrail_blocks` and `<name>/guardrail_errors`.

## Alerts

| Alert | Meaning | First checks |
|---|---|---|
| Gateway 5xx responses | More than one server error per second for five minutes | Cloud Run logs; Vertex AI quota and model availability; database connectivity |
| Gateway at maximum instances | Running at `runtime.max_instances` for ten minutes | Traffic source; whether the limit should rise (it is also a cost bound) |
| Guardrail calls failing | Model Armor errors for five minutes; affected requests are being denied | Model Armor quota; the runtime identity's `modelarmor.user` grant; template location |

Pass notification channel IDs in `observability.notification_channels`; without them the alerts fire but notify no one.

## Guardrail false positives

1. Reproduce with a synthetic prompt, never with real user data.
2. Find which filter matched in the Model Armor response (enable template logging temporarily in a test project if needed).
3. Adjust `security.confidence_level`, or supply your own template with `security.existing_template_id`.
4. Re-run `tests/security/guardrails.sh` to confirm the known-bad fixtures are still blocked.

## Troubleshooting

| Symptom | Likely cause |
|---|---|
| Revision fails to start, image pull error | Cloud Run could not pull from ghcr.io. Mirror the image through an Artifact Registry remote repository and set `runtime.image` to that path with the same digest |
| Revision fails its start-up probe | Database unreachable or schema missing. Check the migration job's last execution and the private services connection |
| `terraform apply` stops at the migration step | gcloud is missing or unauthenticated where Terraform runs, or the job failed. Run the `migration_command` output to see the error |
| 403 or 404 on a model call | The runtime identity lacks model access, the model is not available in that location, or quota is exhausted |
| Every request denied with a guardrail error | Model Armor API not enabled, template in a different location from `security.location`, or the identity lacks `modelarmor.user` |
| Certificate stuck provisioning | The domain's DNS A record does not yet point at `load_balancer_ip` |
| 404 from the load balancer on a valid-looking path | The path is not in the inference allowlist; management paths belong on the admin host |
| Apply rejected by organisation policy | See `docs/permissions.md` |
