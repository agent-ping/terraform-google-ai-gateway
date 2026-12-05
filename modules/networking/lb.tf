locals {
  lb_domains = compact([var.domain, var.admin_domain])
}

resource "google_compute_global_address" "lb" {
  count = var.create_load_balancer ? 1 : 0

  project = var.project_id
  name    = "${var.name}-lb-ip"
}

resource "google_compute_region_network_endpoint_group" "gateway" {
  count = var.create_load_balancer ? 1 : 0

  project               = var.project_id
  region                = var.region
  name                  = "${var.name}-serverless-neg"
  network_endpoint_type = "SERVERLESS"

  cloud_run {
    service = var.cloud_run_service
  }
}

resource "google_compute_backend_service" "inference" {
  count = var.create_load_balancer ? 1 : 0

  project               = var.project_id
  name                  = "${var.name}-inference-backend"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  protocol              = "HTTPS"
  security_policy       = google_compute_security_policy.inference[0].id

  backend {
    group = google_compute_region_network_endpoint_group.gateway[0].id
  }

  log_config {
    enable      = true
    sample_rate = 1
  }
}

resource "google_compute_backend_service" "admin" {
  count = var.create_load_balancer && var.admin_domain != null ? 1 : 0

  project               = var.project_id
  name                  = "${var.name}-admin-backend"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  protocol              = "HTTPS"
  security_policy       = google_compute_security_policy.admin[0].id

  backend {
    group = google_compute_region_network_endpoint_group.gateway[0].id
  }

  # Identity check on top of the source-range allowlist. No OAuth client is
  # set, so IAP uses the Google-managed one.
  dynamic "iap" {
    for_each = length(var.admin_iap_members) > 0 ? [1] : []
    content {
      enabled = true
    }
  }

  log_config {
    enable      = true
    sample_rate = 1
  }

  depends_on = [terraform_data.iap_service_identity]
}

# IAP in front of Cloud Run needs its service identity in the project. Until
# it exists, every signed-in request is refused with HTTP 412. The stable
# provider has no resource for it, so it is created with gcloud (idempotent).
resource "terraform_data" "iap_service_identity" {
  count = var.create_load_balancer && var.admin_domain != null && length(var.admin_iap_members) > 0 ? 1 : 0

  triggers_replace = {
    project = var.project_id
  }

  provisioner "local-exec" {
    command = "gcloud beta services identity create --service=iap.googleapis.com --project ${var.project_id}"
  }
}

resource "google_iap_web_backend_service_iam_member" "admin" {
  for_each = var.create_load_balancer && var.admin_domain != null ? toset(var.admin_iap_members) : toset([])

  project             = var.project_id
  web_backend_service = google_compute_backend_service.admin[0].name
  role                = "roles/iap.httpsResourceAccessor"
  member              = each.value
}

# Unknown hosts fall through to the inference backend, whose policy denies
# every path outside the allowlist.
resource "google_compute_url_map" "https" {
  count = var.create_load_balancer ? 1 : 0

  project         = var.project_id
  name            = "${var.name}-https-urlmap"
  default_service = google_compute_backend_service.inference[0].id

  dynamic "host_rule" {
    for_each = var.admin_domain != null ? [var.admin_domain] : []
    content {
      hosts        = [host_rule.value]
      path_matcher = "admin"
    }
  }

  dynamic "path_matcher" {
    for_each = var.admin_domain != null ? [1] : []
    content {
      name            = "admin"
      default_service = google_compute_backend_service.admin[0].id
    }
  }
}

resource "google_compute_managed_ssl_certificate" "this" {
  count = var.create_load_balancer ? 1 : 0

  project = var.project_id
  # Managed certificates cannot be updated in place, so the name tracks the
  # domain list and a replacement is created before the old one is removed.
  name = "${var.name}-cert-${substr(sha256(join(",", local.lb_domains)), 0, 8)}"

  managed {
    domains = local.lb_domains
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "google_compute_ssl_policy" "modern" {
  count = var.create_load_balancer ? 1 : 0

  project         = var.project_id
  name            = "${var.name}-tls-policy"
  profile         = "MODERN"
  min_tls_version = "TLS_1_2"
}

resource "google_compute_target_https_proxy" "this" {
  count = var.create_load_balancer ? 1 : 0

  project          = var.project_id
  name             = "${var.name}-https-proxy"
  url_map          = google_compute_url_map.https[0].id
  ssl_certificates = [google_compute_managed_ssl_certificate.this[0].id]
  ssl_policy       = google_compute_ssl_policy.modern[0].id
}

resource "google_compute_global_forwarding_rule" "https" {
  count = var.create_load_balancer ? 1 : 0

  project               = var.project_id
  name                  = "${var.name}-https-rule"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  ip_address            = google_compute_global_address.lb[0].id
  port_range            = "443"
  target                = google_compute_target_https_proxy.this[0].id
}

# Port 80 only redirects to HTTPS.
resource "google_compute_url_map" "redirect" {
  count = var.create_load_balancer ? 1 : 0

  project = var.project_id
  name    = "${var.name}-http-redirect-urlmap"

  default_url_redirect {
    https_redirect         = true
    redirect_response_code = "MOVED_PERMANENTLY_DEFAULT"
    strip_query            = false
  }
}

resource "google_compute_target_http_proxy" "redirect" {
  count = var.create_load_balancer ? 1 : 0

  project = var.project_id
  name    = "${var.name}-http-redirect-proxy"
  url_map = google_compute_url_map.redirect[0].id
}

resource "google_compute_global_forwarding_rule" "http" {
  count = var.create_load_balancer ? 1 : 0

  project               = var.project_id
  name                  = "${var.name}-http-redirect-rule"
  load_balancing_scheme = "EXTERNAL_MANAGED"
  ip_address            = google_compute_global_address.lb[0].id
  port_range            = "80"
  target                = google_compute_target_http_proxy.redirect[0].id
}
