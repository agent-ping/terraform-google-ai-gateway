# ADR 0003: Keep credentials out of state; migrate with a one-shot job

- Status: accepted, pending live verification
- Date: 2026-12-05

## Context

Terraform state and plan files are readable by anyone with backend access, and marking an output sensitive does not remove the value from state. The gateway needs three generated credentials: the LiteLLM master key, the salt key that encrypts stored provider credentials, and the database password.

LiteLLM's Secret Manager integration (`key_management_system`) is documented as an Enterprise feature, so the OSS path is Cloud Run's own secret injection.

## Decision

- Generate each credential with an ephemeral `random_password` and write it through write-only arguments (`secret_data_wo` on the secret version, `password_wo` on the SQL user). Terraform 1.11 or later is required. The values exist only during the apply and are not persisted in state or plans.
- Cloud Run reads them from Secret Manager at start-up as environment variables. The rendered `config.yaml` refers to `os.environ/LITELLM_MASTER_KEY` and nothing else.
- Callers who manage their own secrets pass Secret Manager IDs (`persistence.master_key_secret`, `salt_key_secret`, `existing_database_url_secret`, `edition.license_secret`). The module then only adds a secret-level accessor grant for the runtime identity.
- `persistence.credentials_version` rotates the master key and database password together. The salt key is never rotated automatically, because that would make stored provider credentials unreadable.
- Schema migrations run in a Cloud Run job that executes the image's `migrations` component. A `terraform_data` resource runs `gcloud run jobs execute --wait` once per image digest. The service sets `DISABLE_SCHEMA_UPDATE=true` and carries the migration run ID, so a new revision is created only after the job has finished.

## Consequences

- The machine that runs `terraform apply` needs the gcloud CLI. `persistence.run_migrations_on_apply = false` removes that requirement and prints the command instead.
- The `local-exec` provisioner runs one fixed gcloud command built from module inputs. It downloads nothing.
- Rotation changes the database password and the secret in the same apply; running instances keep the old password until their next revision, which the same apply creates.

## Not yet proven

Write-only arguments were confirmed in the provider 8.12.0 schema and exercised under mocked plans. They have not been applied against a real project.
