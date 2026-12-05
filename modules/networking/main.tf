locals {
  create_vpc = var.attach_vpc && var.create_network
  network    = !var.attach_vpc ? null : (local.create_vpc ? google_compute_network.this[0].id : var.network)
  subnetwork = !var.attach_vpc ? null : (local.create_vpc ? google_compute_subnetwork.this[0].id : var.subnetwork)
  create_psa = var.attach_vpc && var.create_private_services_access
}

resource "google_compute_network" "this" {
  count = local.create_vpc ? 1 : 0

  project                 = var.project_id
  name                    = "${var.name}-vpc"
  auto_create_subnetworks = false
}

resource "google_compute_subnetwork" "this" {
  count = local.create_vpc ? 1 : 0

  project                  = var.project_id
  region                   = var.region
  name                     = "${var.name}-subnet"
  network                  = google_compute_network.this[0].id
  ip_cidr_range            = var.subnet_cidr
  private_ip_google_access = true

  log_config {
    aggregation_interval = "INTERVAL_10_MIN"
    flow_sampling        = 0.5
    metadata             = "INCLUDE_ALL_METADATA"
  }
}

# Private services access: lets Cloud SQL take a private address in this VPC.
resource "google_compute_global_address" "private_services" {
  count = local.create_psa ? 1 : 0

  project       = var.project_id
  name          = "${var.name}-private-services-range"
  purpose       = "VPC_PEERING"
  address_type  = "INTERNAL"
  prefix_length = 20
  network       = local.network
}

resource "google_service_networking_connection" "private_services" {
  count = local.create_psa ? 1 : 0

  network                 = local.network
  service                 = "servicenetworking.googleapis.com"
  reserved_peering_ranges = [google_compute_global_address.private_services[0].name]

  # Google refuses to delete the connection for some time after the last
  # Cloud SQL instance on it is removed, which fails a destroy. Abandoning it
  # lets the destroy continue; the peering goes when the network is deleted.
  deletion_policy = "ABANDON"
}
