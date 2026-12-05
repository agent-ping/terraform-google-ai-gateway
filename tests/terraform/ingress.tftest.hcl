mock_provider "google" {}
mock_provider "random" {}

variables {
  project_id = "example-project"
  region     = "europe-west2"
  models = {
    default = {
      provider = "vertex_ai"
      model_id = "example-model"
    }
  }
}

run "production_rejects_direct_ingress" {
  command = plan
  variables {
    profile    = "production"
    networking = { ingress = "direct" }
  }
  expect_failures = [var.networking]
}

run "production_requires_domain" {
  command = plan
  variables {
    profile = "production"
  }
  expect_failures = [var.networking]
}

run "admin_host_requires_source_ranges" {
  command = plan
  variables {
    profile    = "production"
    networking = { domain = "gateway.example.com", admin_domain = "gateway-admin.example.com" }
  }
  expect_failures = [var.networking]
}

run "direct_ingress_rejects_source_ranges" {
  command = plan
  variables {
    networking = { allowed_source_ranges = ["203.0.113.0/24"] }
  }
  expect_failures = [var.networking]
}

run "reuse_requires_network_and_subnetwork" {
  command = plan
  variables {
    networking = { create_network = false, network = "projects/example-project/global/networks/shared" }
  }
  expect_failures = [var.networking]
}

run "subnet_too_small" {
  command = plan
  variables {
    networking = { subnet_cidr = "10.80.0.0/28" }
  }
  expect_failures = [var.networking]
}

run "production_is_load_balancer_only" {
  command = plan
  variables {
    profile = "production"
    networking = {
      domain              = "gateway.example.com"
      admin_domain        = "gateway-admin.example.com"
      admin_source_ranges = ["203.0.113.0/24"]
    }
  }

  assert {
    condition     = module.gateway.ingress == "INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER"
    error_message = "Production must only accept traffic from the load balancer."
  }

  assert {
    condition     = module.gateway.default_uri_disabled == true
    error_message = "The default Cloud Run URL must be disabled in production."
  }

  assert {
    condition     = module.networking.path_allowlist_expr == "request.path == '/v1/chat/completions' || request.path == '/chat/completions' || request.path == '/v1/models' || request.path == '/models' || request.path == '/health/liveliness'"
    error_message = "The inference path allowlist changed; update docs and the manifest with it."
  }

  assert {
    condition     = output.gateway_url == "https://gateway.example.com" && output.openai_base_url == "https://gateway.example.com/v1"
    error_message = "URLs must use the configured domain."
  }

  assert {
    condition     = output.admin_url == "https://gateway-admin.example.com/ui"
    error_message = "The admin UI must be served on the admin host."
  }
}

run "production_without_admin_host_has_no_admin_url" {
  command = plan
  variables {
    profile    = "production"
    networking = { domain = "gateway.example.com" }
  }

  assert {
    condition     = output.admin_url == null
    error_message = "Without an admin host the UI is unreachable and no URL may be advertised."
  }
}

run "minimal_is_direct_and_says_so" {
  command = plan

  assert {
    condition     = module.gateway.ingress == "INGRESS_TRAFFIC_ALL"
    error_message = "Minimal uses the Cloud Run URL directly."
  }

  assert {
    condition     = anytrue([for l in output.guardrail_coverage.limitations : strcontains(l, "no path allowlist")])
    error_message = "Direct ingress must list the missing path allowlist as a limitation."
  }

  assert {
    condition     = length(output.guardrail_coverage.path_allowlist) == 0
    error_message = "No path allowlist may be claimed for direct ingress."
  }
}

run "reuse_existing_network" {
  command = plan
  variables {
    networking = {
      create_network                 = false
      network                        = "projects/example-project/global/networks/shared"
      subnetwork                     = "projects/example-project/regions/europe-west2/subnetworks/gateway"
      create_private_services_access = false
    }
  }

  assert {
    condition     = module.networking.network == "projects/example-project/global/networks/shared"
    error_message = "The supplied network must be used unchanged."
  }

  assert {
    condition     = module.networking.created_network == false && module.networking.private_services_connection == null
    error_message = "No network or peering may be created when reusing."
  }
}

run "egress_is_private_ranges_by_default" {
  command = plan

  assert {
    condition     = module.gateway.vpc_egress == "PRIVATE_RANGES_ONLY"
    error_message = "Default egress changed."
  }
}

run "restrict_egress_routes_all_traffic_through_the_vpc" {
  command = plan
  variables {
    networking = { restrict_egress = true }
  }

  assert {
    condition     = module.gateway.vpc_egress == "ALL_TRAFFIC"
    error_message = "restrict_egress must send all outbound traffic through the VPC."
  }
}

run "restrict_egress_rejected_when_stateless" {
  command = plan
  variables {
    persistence = { stateless = true }
    networking  = { restrict_egress = true }
  }
  expect_failures = [var.networking]
}

run "admin_iap_is_off_by_default" {
  command = plan
  variables {
    profile = "production"
    networking = {
      domain              = "gateway.example.com"
      admin_domain        = "gateway-admin.example.com"
      admin_source_ranges = ["203.0.113.0/24"]
    }
  }

  assert {
    condition     = module.networking.admin_iap_enabled == false
    error_message = "IAP must be opt-in."
  }
}

run "admin_iap_members_turn_on_iap_and_grant_access" {
  command = plan
  variables {
    profile = "production"
    networking = {
      domain              = "gateway.example.com"
      admin_domain        = "gateway-admin.example.com"
      admin_source_ranges = ["203.0.113.0/24"]
      admin_iap_members   = ["group:platform-admins@example.com"]
    }
  }

  assert {
    condition     = module.networking.admin_iap_enabled == true
    error_message = "admin_iap_members must enable IAP on the admin backend."
  }
}

run "admin_iap_needs_an_admin_host" {
  command = plan
  variables {
    profile = "production"
    networking = {
      domain            = "gateway.example.com"
      admin_iap_members = ["group:platform-admins@example.com"]
    }
  }
  expect_failures = [var.networking]
}

run "restrict_egress_adds_a_private_guardrail_endpoint" {
  command = plan
  variables {
    networking = { restrict_egress = true }
  }

  assert {
    condition     = module.networking.guardrail_private_host == "modelarmor.${var.region}.rep.googleapis.com"
    error_message = "Model Armor needs a private regional endpoint when egress is restricted."
  }
}

run "no_private_guardrail_endpoint_by_default" {
  command = plan

  assert {
    condition     = module.networking.guardrail_private_host == null
    error_message = "The private endpoint must only exist with restrict_egress."
  }
}

run "restrict_egress_rejects_a_guardrail_in_another_region" {
  command = plan
  variables {
    networking = { restrict_egress = true }
    security   = { location = "us-east4" }
  }
  expect_failures = [var.networking]
}
