# With all outbound traffic sent through the VPC, Private Google Access still
# reaches the standard Google API hosts, but not regional endpoints
# (*.rep.googleapis.com). Model Armor only has regional endpoints, so it gets
# a Private Service Connect endpoint and a private DNS zone that points the
# regional host name at it.
locals {
  guardrail_endpoint = var.attach_vpc && var.restrict_egress && var.guardrail_location != null
  guardrail_host     = local.guardrail_endpoint ? "modelarmor.${var.guardrail_location}.rep.googleapis.com" : null
}

resource "google_compute_address" "guardrail_endpoint" {
  count = local.guardrail_endpoint ? 1 : 0

  project      = var.project_id
  region       = var.region
  name         = "${var.name}-model-armor-endpoint-ip"
  address_type = "INTERNAL"
  subnetwork   = local.subnetwork
}

resource "google_network_connectivity_regional_endpoint" "guardrail" {
  count = local.guardrail_endpoint ? 1 : 0

  project           = var.project_id
  location          = var.region
  name              = "${var.name}-model-armor-endpoint"
  description       = "Private path from the AI gateway to Model Armor."
  target_google_api = local.guardrail_host
  access_type       = "REGIONAL"
  address           = google_compute_address.guardrail_endpoint[0].id
  network           = local.network
  subnetwork        = local.subnetwork
}

resource "google_dns_managed_zone" "guardrail" {
  count = local.guardrail_endpoint ? 1 : 0

  project     = var.project_id
  name        = "${var.name}-model-armor-dns"
  dns_name    = "${local.guardrail_host}."
  description = "Points the Model Armor regional endpoint at the private endpoint."
  visibility  = "private"

  private_visibility_config {
    networks {
      network_url = local.network
    }
  }
}

resource "google_dns_record_set" "guardrail" {
  count = local.guardrail_endpoint ? 1 : 0

  project      = var.project_id
  managed_zone = google_dns_managed_zone.guardrail[0].name
  name         = google_dns_managed_zone.guardrail[0].dns_name
  type         = "A"
  ttl          = 300
  rrdatas      = [google_compute_address.guardrail_endpoint[0].address]

  depends_on = [google_network_connectivity_regional_endpoint.guardrail]
}
