# Permissions

Five identities are involved. Keep them separate.

**These role lists were derived from the resources the module declares. They have not been confirmed by a live apply**, so expect to adjust them, and prefer narrower custom roles once you know what your organisation allows.

## 1. Bootstrap (once per project, by a project owner or platform team)

- Link billing to the project.
- Create the Terraform state bucket (versioned, uniform access, restricted to the planner and deployer).
- Enable `cloudresourcemanager.googleapis.com` yourself if Terraform will run as a service account. The module cannot enable it: Terraform needs it to read which APIs are on, and a plan run as a service account failed without it.
- Enable APIs, or let the deployer do it (`roles/serviceusage.serviceUsageAdmin`). With `enable_apis = false` the module enables nothing.
- Make sure the Vertex AI model you intend to use is available to the project in the chosen region, with quota.

### APIs

| API | Needed when |
|---|---|
| `run.googleapis.com`, `secretmanager.googleapis.com`, `storage.googleapis.com`, `aiplatform.googleapis.com`, `iam.googleapis.com`, `logging.googleapis.com`, `monitoring.googleapis.com` | Always |
| `modelarmor.googleapis.com` | `security.enabled` (default) |
| `dlp.googleapis.com` | `security.pii = "redact"` |
| `compute.googleapis.com` | A VPC or the load balancer is used (everything except stateless minimal) |
| `sqladmin.googleapis.com`, `servicenetworking.googleapis.com` | The module manages the database (default) |

## 2. Planner (read-only)

Used for `terraform plan` and for discovering existing resources.

- `roles/viewer` on the project
- `roles/iam.securityReviewer` (to read IAM policies)
- Read and write on the state bucket prefix (planning takes a state lock)

The planner must not be able to read the master key or the salt key. `roles/viewer` does not include `secretmanager.versions.access`.

One exception, when the module manages the database: once the first apply has run, every plan reads the database password (`<name>-db-password`) back from Secret Manager, in memory only, so that the database user is always set from the stored value. Grant the planner `roles/secretmanager.secretAccessor` on that one secret, not on the project. The password alone does not reach the database, which has no public address.

## 3. Deployer (applies the reviewed plan)

| Role | Why |
|---|---|
| `roles/run.admin` | Service and migration job |
| `roles/iam.serviceAccountAdmin`, `roles/iam.serviceAccountUser` | Create the runtime identity and attach it |
| `roles/resourcemanager.projectIamAdmin` | Grant the runtime identity `aiplatform.user` and `modelarmor.user`. This is a powerful role; see below |
| `roles/secretmanager.admin` | Create secrets, write versions, set secret-level IAM |
| `roles/storage.admin` | Config bucket and its IAM |
| `roles/modelarmor.admin` | Model Armor template |
| `roles/monitoring.editor`, `roles/logging.configWriter` | Alerts, dashboard, log-based metrics |
| `roles/cloudsql.admin` | Database (unless stateless or existing) |
| `roles/compute.networkAdmin` | VPC, subnet, private services range, load balancer |
| `roles/compute.securityAdmin` | Cloud Armor policies, TLS policy |
| `roles/servicenetworking.networksAdmin` | Private services connection |
| `roles/dlp.admin` | Only for `pii = "redact"` |

The module makes these project-level IAM grants and no others:

- runtime service account → `roles/aiplatform.user`
- runtime service account → `roles/modelarmor.user`
- Model Armor service agent → `roles/dlp.user`, `roles/dlp.reader` (only for `pii = "redact"` with a module-created template)

It never changes organisation policies, floor settings or grants unrelated to the gateway. If your deployer may not hold `projectIamAdmin`, have a platform team create those bindings and import or pre-create them.

## 4. Runtime (the gateway service account, created by the module)

| Grant | Scope |
|---|---|
| `roles/aiplatform.user` | Project |
| `roles/modelarmor.user` | Project |
| `roles/secretmanager.secretAccessor` | Each of its own secrets only |
| `roles/storage.objectViewer` | The config bucket only |

It cannot create or change guardrail templates, secrets, or infrastructure.

## 5. CI

Use workload identity federation; do not create service account keys. Pull requests from forks must not receive deployment credentials. The provided `ci.yml` needs no cloud credentials at all. `live.yml` is manual, ships disabled, and expects a federated deployer identity bound to a sandbox project with a budget.

## Organisation policies that can block a deployment

| Constraint | Effect | What to do |
|---|---|---|
| `constraints/run.managed.requireInvokerIam` | Blocks `invoker_iam_disabled`, which the service uses because callers authenticate with LiteLLM keys | Request an exception for this service |
| `constraints/run.allowedIngress` | May forbid `all` ingress | Use the production profile (load-balancer-only ingress) |
| `constraints/sql.restrictPublicIp` | None; the instance has no public IP | — |
| `constraints/gcp.resourceLocations` | May forbid the region, or the automatic replication used for secrets | Choose an allowed region; pre-create secrets with user-managed replication and pass their IDs |
| `constraints/compute.restrictLoadBalancerCreationForTypes` | May forbid external load balancers | Private ingress is planned, not available |

## Reusing and importing

- **Network:** set `networking.create_network = false` and pass `network` and `subnetwork` self links (subnet `/26` or larger, in the region). Set `create_private_services_access = false` if the VPC already peers with Google services. The module then creates nothing in that VPC except the Cloud SQL private address and Cloud Run's egress interfaces.
- **Database:** pass `persistence.existing_database_url_secret`, the ID of a secret holding a full PostgreSQL URL. The module then creates no database and no migration job; run LiteLLM's migrations yourself.
- **Secrets:** pass `persistence.master_key_secret`, `salt_key_secret` or `edition.license_secret`. The module adds one accessor binding per secret for the runtime identity and changes nothing else about them.
- **Model Armor template:** pass `security.existing_template_id`. The module then creates no template and its filter inputs are ignored; your template decides what is blocked.
- **Importing** existing resources into this module's state is not supported by a documented procedure. Do not `terraform import` infrastructure you did not create for the gateway without a reviewed plan.
