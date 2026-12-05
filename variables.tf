variable "project_id" {
  description = "Google Cloud project that owns every resource this module creates."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.project_id))
    error_message = "project_id must be a valid Google Cloud project ID (6-30 characters, lowercase letters, digits and hyphens)."
  }
}

variable "region" {
  description = "Region for Cloud Run, Cloud SQL and, unless security.location overrides it, the Model Armor template. Check that Model Armor and your chosen models are available there."
  type        = string

  validation {
    condition     = can(regex("^[a-z]+-[a-z]+[0-9]+$", var.region))
    error_message = "region must be a Google Cloud region name such as europe-west2."
  }
}

variable "name" {
  description = "Prefix for resource names. Keep it short: several Google Cloud resources limit name length."
  type        = string
  default     = "ai-gateway"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,22}[a-z0-9]$", var.name))
    error_message = "name must be 3-24 characters: lowercase letters, digits and hyphens, starting with a letter."
  }
}

variable "profile" {
  description = "Deployment profile: minimal (evaluation, scale to zero, direct Cloud Run URL) or production (load balancer, Cloud Armor, warm capacity)."
  type        = string
  default     = "minimal"

  validation {
    condition     = contains(["minimal", "production"], var.profile)
    error_message = "profile must be \"minimal\" or \"production\". Other profiles are not supported in this release."
  }
}

variable "edition" {
  description = "LiteLLM edition. \"oss\" needs no licence. \"enterprise\" requires license_secret: the ID of an existing Secret Manager secret that holds a licence key you bought from the LiteLLM vendor."
  type = object({
    type           = optional(string, "oss")
    license_secret = optional(string)
  })
  default = {}

  validation {
    condition     = contains(["oss", "enterprise"], var.edition.type)
    error_message = "edition.type must be \"oss\" or \"enterprise\"."
  }

  validation {
    condition     = var.edition.type != "enterprise" || var.edition.license_secret != null
    error_message = "edition.type = \"enterprise\" requires edition.license_secret (an existing Secret Manager secret ID). This module does not supply a licence."
  }

  validation {
    condition     = var.edition.type != "oss" || var.edition.license_secret == null
    error_message = "edition.license_secret is only valid with edition.type = \"enterprise\"."
  }
}

variable "models" {
  description = "Model aliases served by the gateway, keyed by the alias clients send as \"model\". Only provider \"vertex_ai\" is supported in this release; it authenticates with the gateway's service account, so no API key is involved."
  type = map(object({
    provider       = string
    model_id       = string
    location       = optional(string)
    api_key_secret = optional(string)
  }))

  validation {
    condition     = length(var.models) > 0
    error_message = "models must define at least one alias."
  }

  validation {
    condition     = alltrue([for alias, _ in var.models : can(regex("^[A-Za-z0-9][A-Za-z0-9._-]{0,62}$", alias))])
    error_message = "Model aliases must be 1-63 characters: letters, digits, dot, underscore and hyphen."
  }

  validation {
    condition     = alltrue([for _, m in var.models : m.provider == "vertex_ai"])
    error_message = "Only provider \"vertex_ai\" is supported in this release. External providers are planned and are rejected rather than deployed without verified guardrail coverage."
  }

  validation {
    condition     = alltrue([for _, m in var.models : m.api_key_secret == null])
    error_message = "api_key_secret must not be set for provider \"vertex_ai\": it uses the gateway service account."
  }

  validation {
    condition     = alltrue([for _, m in var.models : length(trimspace(m.model_id)) > 0])
    error_message = "Every model needs a non-empty model_id."
  }
}

variable "security" {
  description = "Guardrail policy, enforced through Google Model Armor. Requests for behaviour this release cannot enforce are rejected at plan time rather than silently dropped."
  type = object({
    enabled              = optional(bool, true)
    enforcement          = optional(string, "block")
    failure_mode         = optional(string, "closed")
    prompt_attacks       = optional(bool, true)
    pii                  = optional(string, "block")
    content_safety       = optional(bool, true)
    malicious_uri        = optional(bool, true)
    streaming            = optional(string, "deny")
    confidence_level     = optional(string, "MEDIUM_AND_ABOVE")
    pii_info_types       = optional(list(string), ["EMAIL_ADDRESS", "PHONE_NUMBER", "CREDIT_CARD_NUMBER", "IBAN_CODE", "US_SOCIAL_SECURITY_NUMBER"])
    location             = optional(string)
    existing_template_id = optional(string)
  })
  default = {}

  validation {
    condition     = var.security.enforcement == "block"
    error_message = "security.enforcement must be \"block\". Audit-only mode is planned; its non-blocking behaviour has not been tested, so it is rejected."
  }

  validation {
    condition     = var.security.failure_mode == "closed"
    error_message = "security.failure_mode must be \"closed\". Fail-open is only meaningful with audit-only enforcement, which is not supported in this release."
  }

  validation {
    condition     = contains(["off", "block", "redact"], var.security.pii)
    error_message = "security.pii must be \"off\", \"block\" or \"redact\". \"detect\" needs audit-only enforcement, which is not supported in this release."
  }

  validation {
    condition     = var.security.streaming == "deny"
    error_message = "security.streaming must be \"deny\". Streaming output inspection has not been verified for this release, so streamed requests are rejected by the gateway."
  }

  validation {
    condition     = contains(["LOW_AND_ABOVE", "MEDIUM_AND_ABOVE", "HIGH"], var.security.confidence_level)
    error_message = "security.confidence_level must be LOW_AND_ABOVE, MEDIUM_AND_ABOVE or HIGH."
  }

  validation {
    condition     = var.security.pii != "redact" || var.security.existing_template_id != null || length(var.security.pii_info_types) > 0
    error_message = "security.pii = \"redact\" needs at least one entry in security.pii_info_types."
  }

  validation {
    condition     = var.security.existing_template_id == null || can(regex("^[a-zA-Z0-9_-]{1,63}$", var.security.existing_template_id))
    error_message = "security.existing_template_id must be the short template ID (not the full resource path) of a template in this project and location."
  }

  validation {
    condition     = !var.security.enabled || var.security.existing_template_id != null || var.security.prompt_attacks || var.security.content_safety || var.security.malicious_uri || var.security.pii != "off"
    error_message = "security.enabled = true needs at least one check (prompt_attacks, content_safety, malicious_uri or pii). Set security.enabled = false to deploy an explicitly unprotected proxy."
  }
}

variable "runtime" {
  description = "Cloud Run settings. image must be pinned by digest; the default is the upstream LiteLLM release recorded in docs/compatibility.md. Null instance counts take the profile default. max_request_size_mb is only enforced by LiteLLM Enterprise; with the OSS edition the limit is Cloud Run's 32 MB. mirror_image = true pulls the image through an Artifact Registry remote repository in your project instead of straight from ghcr.io."
  type = object({
    image                   = optional(string, "ghcr.io/berriai/litellm@sha256:3c608333c550304e7fbfa2bcfc0cb9d6a901bba99d9b797d0ea1e3dcb268ed6f")
    cpu                     = optional(string, "1")
    memory                  = optional(string, "2Gi")
    min_instances           = optional(number)
    max_instances           = optional(number)
    concurrency             = optional(number, 40)
    request_timeout_seconds = optional(number, 300)
    max_request_size_mb     = optional(number, 10)
    ui_enabled              = optional(bool, true)
    mirror_image            = optional(bool, false)
  })
  default = {}

  validation {
    condition     = can(regex("@sha256:[0-9a-f]{64}$", var.runtime.image))
    error_message = "runtime.image must be pinned by digest (…@sha256:<64 hex characters>). Mutable tags such as latest are rejected."
  }

  validation {
    condition     = !var.runtime.mirror_image || startswith(var.runtime.image, "ghcr.io/")
    error_message = "runtime.mirror_image only mirrors images hosted on ghcr.io. For another registry, mirror it yourself and set runtime.image to the mirrored path."
  }

  validation {
    condition     = var.runtime.max_instances == null || try(var.runtime.max_instances >= 1 && var.runtime.max_instances <= 100, false)
    error_message = "runtime.max_instances must be between 1 and 100."
  }

  validation {
    condition     = var.runtime.min_instances == null || try(var.runtime.min_instances >= 0 && var.runtime.min_instances <= 100, false)
    error_message = "runtime.min_instances must be between 0 and 100."
  }

  validation {
    condition     = var.runtime.min_instances == null || var.runtime.max_instances == null || try(var.runtime.min_instances <= var.runtime.max_instances, false)
    error_message = "runtime.min_instances must not exceed runtime.max_instances."
  }

  validation {
    condition     = var.runtime.concurrency >= 1 && var.runtime.concurrency <= 1000
    error_message = "runtime.concurrency must be between 1 and 1000."
  }

  validation {
    condition     = var.runtime.request_timeout_seconds >= 10 && var.runtime.request_timeout_seconds <= 3600
    error_message = "runtime.request_timeout_seconds must be between 10 and 3600."
  }

  validation {
    condition     = var.runtime.max_request_size_mb >= 1 && var.runtime.max_request_size_mb <= 32
    error_message = "runtime.max_request_size_mb must be between 1 and 32 (the Cloud Run HTTP/1 request limit)."
  }
}

variable "networking" {
  description = "Network and ingress. ingress is \"direct\" (Cloud Run URL; minimal only) or \"load_balancer\" (global HTTPS load balancer with Cloud Armor; needs domain). Null ingress takes the profile default. admin_iap_members puts Identity-Aware Proxy in front of the admin host, on top of the source-range allowlist, and lets only those IAM members sign in. restrict_egress = true sends all outbound traffic through the VPC, so the gateway reaches Google APIs by Private Google Access and nothing else unless the network has a NAT gateway. To reuse a network, set create_network = false and pass network and subnetwork self links."
  type = object({
    create_network                 = optional(bool, true)
    network                        = optional(string)
    subnetwork                     = optional(string)
    subnet_cidr                    = optional(string, "10.80.0.0/24")
    create_private_services_access = optional(bool, true)
    ingress                        = optional(string)
    domain                         = optional(string)
    admin_domain                   = optional(string)
    allowed_source_ranges          = optional(list(string), [])
    admin_source_ranges            = optional(list(string), [])
    rate_limit_per_minute          = optional(number, 600)
    restrict_egress                = optional(bool, false)
    admin_iap_members              = optional(list(string), [])
  })
  default = {}

  validation {
    condition     = var.networking.ingress == null || try(contains(["direct", "load_balancer"], var.networking.ingress), false)
    error_message = "networking.ingress must be \"direct\" or \"load_balancer\"."
  }

  validation {
    condition     = var.networking.create_network || (var.networking.network != null && var.networking.subnetwork != null)
    error_message = "networking.create_network = false requires both networking.network and networking.subnetwork."
  }

  validation {
    condition     = !var.networking.create_network || (var.networking.network == null && var.networking.subnetwork == null)
    error_message = "networking.network and networking.subnetwork are only used with create_network = false."
  }

  validation {
    condition     = can(cidrhost(var.networking.subnet_cidr, 0)) && try(tonumber(split("/", var.networking.subnet_cidr)[1]) <= 26, false)
    error_message = "networking.subnet_cidr must be a valid CIDR of /26 or larger (Cloud Run Direct VPC egress requirement)."
  }

  validation {
    condition     = alltrue([for r in concat(var.networking.allowed_source_ranges, var.networking.admin_source_ranges) : can(cidrhost(r, 0))])
    error_message = "allowed_source_ranges and admin_source_ranges must be valid CIDR ranges."
  }

  validation {
    condition     = var.networking.admin_domain == null || length(var.networking.admin_source_ranges) > 0
    error_message = "networking.admin_domain requires admin_source_ranges: the admin UI and management API are never exposed without a source-range allowlist."
  }

  validation {
    condition     = var.networking.admin_domain == null || var.networking.domain != null
    error_message = "networking.admin_domain requires networking.domain."
  }

  validation {
    condition     = var.networking.admin_domain == null || try(var.networking.admin_domain != var.networking.domain, false)
    error_message = "networking.admin_domain must differ from networking.domain."
  }

  validation {
    condition     = !(var.profile == "production" && try(var.networking.ingress == "direct", false))
    error_message = "profile = \"production\" does not allow networking.ingress = \"direct\": production traffic must enter through the load balancer."
  }

  validation {
    condition     = (var.networking.ingress == null ? var.profile == "production" : var.networking.ingress == "load_balancer") ? var.networking.domain != null : var.networking.domain == null
    error_message = "Load balancer ingress (the production default) requires networking.domain; direct ingress must not set networking.domain or networking.admin_domain."
  }

  validation {
    condition     = (var.networking.ingress == null ? var.profile == "production" : var.networking.ingress == "load_balancer") || length(var.networking.allowed_source_ranges) == 0
    error_message = "networking.allowed_source_ranges needs load balancer ingress. Direct ingress cannot filter by source range, so the request is rejected rather than ignored."
  }

  validation {
    condition     = length(var.networking.admin_iap_members) == 0 || var.networking.admin_domain != null
    error_message = "networking.admin_iap_members needs networking.admin_domain: Identity-Aware Proxy protects the admin host."
  }

  validation {
    condition     = alltrue([for m in var.networking.admin_iap_members : can(regex("^(user|group|serviceAccount|domain):.+", m))])
    error_message = "networking.admin_iap_members entries must be IAM members such as \"group:platform-admins@example.com\"."
  }

  validation {
    condition     = !(var.networking.restrict_egress && var.security.enabled) || var.security.location == null || try(var.security.location == var.region, false)
    error_message = "networking.restrict_egress needs Model Armor in the same region as the gateway (leave security.location unset): the private endpoint to it is regional."
  }

  validation {
    condition     = !(var.networking.restrict_egress && var.persistence.stateless)
    error_message = "networking.restrict_egress needs the VPC attachment, which a stateless deployment does not have."
  }

  validation {
    condition     = var.networking.rate_limit_per_minute >= 1 && var.networking.rate_limit_per_minute <= 100000
    error_message = "networking.rate_limit_per_minute must be between 1 and 100000."
  }
}

variable "persistence" {
  description = "Database and credentials. stateless = true (minimal only) deploys no database: virtual keys, budgets, teams and UI configuration are unavailable. Secret inputs are IDs of existing Secret Manager secrets; when null the module creates the secret and writes a generated value that never enters Terraform state."
  type = object({
    stateless                    = optional(bool, false)
    tier                         = optional(string)
    disk_size_gb                 = optional(number, 10)
    availability_type            = optional(string, "ZONAL")
    backup_retention_days        = optional(number, 7)
    deletion_protection          = optional(bool)
    existing_database_url_secret = optional(string)
    master_key_secret            = optional(string)
    salt_key_secret              = optional(string)
    run_migrations_on_apply      = optional(bool, true)
    credentials_version          = optional(number, 1)
  })
  default = {}

  validation {
    condition     = contains(["ZONAL", "REGIONAL"], var.persistence.availability_type)
    error_message = "persistence.availability_type must be ZONAL or REGIONAL."
  }

  validation {
    condition     = !(var.persistence.stateless && var.persistence.existing_database_url_secret != null)
    error_message = "persistence.stateless and persistence.existing_database_url_secret are mutually exclusive."
  }

  validation {
    condition     = !(var.persistence.stateless && var.profile == "production")
    error_message = "persistence.stateless is only available with profile = \"minimal\"."
  }

  validation {
    condition     = var.persistence.disk_size_gb >= 10
    error_message = "persistence.disk_size_gb must be at least 10."
  }

  validation {
    condition     = var.persistence.backup_retention_days >= 1 && var.persistence.backup_retention_days <= 365
    error_message = "persistence.backup_retention_days must be between 1 and 365."
  }

  validation {
    condition     = var.persistence.credentials_version >= 1
    error_message = "persistence.credentials_version must be 1 or greater. Increase it to rotate generated credentials."
  }
}

variable "encryption" {
  description = "Encryption at rest. kms_key_name is the full resource name of a Cloud KMS key in the same region as the gateway; it then encrypts the database, the generated secrets, the configuration bucket and the image mirror. Null uses Google-managed keys. The module does not create the key or grant access to it: the Cloud SQL, Secret Manager, Cloud Storage and (with the mirror) Artifact Registry service agents need roles/cloudkms.cryptoKeyEncrypterDecrypter on it first. Set it at first deployment; changing it later replaces the database and the generated secrets."
  type = object({
    kms_key_name = optional(string)
  })
  default = {}

  validation {
    condition     = var.encryption.kms_key_name == null || can(regex("^projects/[^/]+/locations/[^/]+/keyRings/[^/]+/cryptoKeys/[^/]+$", var.encryption.kms_key_name))
    error_message = "encryption.kms_key_name must be a full key name: projects/<project>/locations/<region>/keyRings/<ring>/cryptoKeys/<key>."
  }

  validation {
    condition     = var.encryption.kms_key_name == null || try(split("/", var.encryption.kms_key_name)[3] == var.region, false)
    error_message = "encryption.kms_key_name must be in the same location as region: Cloud SQL, the bucket and the secrets are regional."
  }
}

variable "observability" {
  description = "Logging and alerting. Prompt and response bodies are never logged in this release."
  type = object({
    log_payloads          = optional(bool, false)
    create_alerts         = optional(bool, true)
    create_dashboard      = optional(bool, false)
    notification_channels = optional(list(string), [])
  })
  default = {}

  validation {
    condition     = var.observability.log_payloads == false
    error_message = "observability.log_payloads = true is not supported in this release. Payload logging is planned and is rejected rather than partially honoured."
  }
}

variable "agentping" {
  description = "Optional Agent Ping telemetry export. Off by default and not implemented in this release; the gateway has no Agent Ping dependency."
  type = object({
    enabled = optional(bool, false)
  })
  default = {}

  validation {
    condition     = var.agentping.enabled == false
    error_message = "agentping.enabled = true is not supported in this release. The telemetry export is planned."
  }
}

variable "labels" {
  description = "Labels added to every resource that supports them, for example owner, environment and cost centre."
  type        = map(string)
  default     = {}

  validation {
    condition = alltrue([
      for k, v in var.labels : can(regex("^[a-z][a-z0-9_-]{0,62}$", k)) && can(regex("^[a-z0-9_-]{0,63}$", v))
    ])
    error_message = "Label keys and values must use lowercase letters, digits, underscores and hyphens (keys start with a letter, 63 characters maximum)."
  }
}

variable "enable_apis" {
  description = "Enable the Google Cloud APIs the module needs. Set false when APIs are managed elsewhere; docs/permissions.md lists them."
  type        = bool
  default     = true
}
