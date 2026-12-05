locals {
  # Exact comparisons, not a regular expression: Cloud Armor rejected the
  # anchored alternation when it was tried live. An expression may hold at
  # most five sub-expressions, so the path list is capped at five.
  path_allowlist_expr = join(" || ", [for p in var.inference_paths : "request.path == '${p}'"])
  inference_chunks    = chunklist(var.allowed_source_ranges, 10)
  admin_chunks        = chunklist(var.admin_source_ranges, 10)
  restrict_sources    = length(var.allowed_source_ranges) > 0
}

# Inference host: only the supported API paths, optional source allowlist,
# per-client rate limit. Anything unmatched is denied.
resource "google_compute_security_policy" "inference" {
  count = var.create_load_balancer ? 1 : 0

  project     = var.project_id
  name        = "${var.name}-inference-policy"
  description = "AI gateway inference ingress: path allowlist, rate limit, default deny."

  rule {
    priority    = 1000
    action      = "deny(404)"
    description = "Deny every path that is not a supported inference endpoint."
    match {
      expr {
        expression = "!(${local.path_allowlist_expr})"
      }
    }
  }

  dynamic "rule" {
    for_each = local.restrict_sources ? { for i, c in local.inference_chunks : i => c } : { 0 = ["*"] }
    content {
      priority    = 2000 + tonumber(rule.key)
      action      = "throttle"
      description = "Rate limit allowed clients per source address."
      match {
        versioned_expr = "SRC_IPS_V1"
        config {
          src_ip_ranges = rule.value
        }
      }
      rate_limit_options {
        conform_action = "allow"
        exceed_action  = "deny(429)"
        enforce_on_key = "IP"
        rate_limit_threshold {
          count        = var.rate_limit_per_minute
          interval_sec = 60
        }
      }
    }
  }

  rule {
    priority    = 2147483647
    action      = "deny(403)"
    description = "Default deny."
    match {
      versioned_expr = "SRC_IPS_V1"
      config {
        src_ip_ranges = ["*"]
      }
    }
  }
}

# Admin host: UI and management API, reachable only from the listed ranges.
resource "google_compute_security_policy" "admin" {
  count = var.create_load_balancer && var.admin_domain != null ? 1 : 0

  project     = var.project_id
  name        = "${var.name}-admin-policy"
  description = "AI gateway admin ingress: source allowlist, default deny."

  dynamic "rule" {
    for_each = { for i, c in local.admin_chunks : i => c }
    content {
      priority    = 1000 + tonumber(rule.key)
      action      = "allow"
      description = "Allow administrators from approved source ranges."
      match {
        versioned_expr = "SRC_IPS_V1"
        config {
          src_ip_ranges = rule.value
        }
      }
    }
  }

  rule {
    priority    = 2147483647
    action      = "deny(403)"
    description = "Default deny."
    match {
      versioned_expr = "SRC_IPS_V1"
      config {
        src_ip_ranges = ["*"]
      }
    }
  }
}
