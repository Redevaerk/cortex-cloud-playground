locals {
  region = "europe-west1"
  zone   = "europe-west1-b"
}

################################################################################
# Project
################################################################################

resource "random_id" "project" {
  byte_length = 3
}

resource "google_project" "this" {
  name            = trimsuffix(var.name_prefix, "-")
  project_id      = "${var.name_prefix}${random_id.project.hex}"
  org_id          = var.org_id
  billing_account = var.billing_account
  deletion_policy = "DELETE"
}

resource "google_project_service" "this" {
  for_each = toset([
    "compute.googleapis.com",
    "container.googleapis.com",
    "binaryauthorization.googleapis.com",
    "cloudkms.googleapis.com",
    "containeranalysis.googleapis.com",
    "artifactregistry.googleapis.com",
    "networkmanagement.googleapis.com",
  ])

  project            = google_project.this.project_id
  service            = each.value
  disable_on_destroy = false
}

################################################################################
# Network
################################################################################

locals {
  # VPC Flow Logs on every subnet when enabled (empty list = log_config omitted = off).
  vpc_flow_logs = var.vpc_flow_logs_enabled ? [{
    aggregation_interval = "INTERVAL_5_SEC"
    flow_sampling        = 1.0
    metadata             = "INCLUDE_ALL_METADATA"
  }] : []
}

resource "google_compute_network" "this" {
  project                 = google_project.this.project_id
  name                    = "${var.name_prefix}vpc"
  auto_create_subnetworks = false

  depends_on = [google_project_service.this]
}

# Public: workloads here need an external IP to reach the internet.
resource "google_compute_subnetwork" "public" {
  project       = google_project.this.project_id
  name          = "${var.name_prefix}public"
  region        = local.region
  network       = google_compute_network.this.id
  ip_cidr_range = "10.10.0.0/24"

  dynamic "log_config" {
    for_each = local.vpc_flow_logs
    content {
      aggregation_interval = log_config.value.aggregation_interval
      flow_sampling        = log_config.value.flow_sampling
      metadata             = log_config.value.metadata
    }
  }

  secondary_ip_range {
    range_name    = "pods"
    ip_cidr_range = "10.110.0.0/16"
  }

  secondary_ip_range {
    range_name    = "services"
    ip_cidr_range = "10.111.0.0/20"
  }
}

# Private: no external IPs, internet egress via Cloud NAT.
resource "google_compute_subnetwork" "private" {
  project                  = google_project.this.project_id
  name                     = "${var.name_prefix}private"
  region                   = local.region
  network                  = google_compute_network.this.id
  ip_cidr_range            = "10.20.0.0/24"
  private_ip_google_access = true

  dynamic "log_config" {
    for_each = local.vpc_flow_logs
    content {
      aggregation_interval = log_config.value.aggregation_interval
      flow_sampling        = log_config.value.flow_sampling
      metadata             = log_config.value.metadata
    }
  }

  secondary_ip_range {
    range_name    = "pods"
    ip_cidr_range = "10.120.0.0/16"
  }

  secondary_ip_range {
    range_name    = "services"
    ip_cidr_range = "10.121.0.0/20"
  }
}

# Isolated: no internet. Only Google APIs via Private Google Access (needed by
# GKE nodes to register and pull system images). NAT only when toggled on.
resource "google_compute_subnetwork" "isolated" {
  project                  = google_project.this.project_id
  name                     = "${var.name_prefix}isolated"
  region                   = local.region
  network                  = google_compute_network.this.id
  ip_cidr_range            = "10.30.0.0/24"
  private_ip_google_access = true

  dynamic "log_config" {
    for_each = local.vpc_flow_logs
    content {
      aggregation_interval = log_config.value.aggregation_interval
      flow_sampling        = log_config.value.flow_sampling
      metadata             = log_config.value.metadata
    }
  }

  secondary_ip_range {
    range_name    = "pods"
    ip_cidr_range = "10.100.0.0/16"
  }

  secondary_ip_range {
    range_name    = "services"
    ip_cidr_range = "10.101.0.0/20"
  }
}

resource "google_compute_router" "this" {
  project = google_project.this.project_id
  name    = "${var.name_prefix}router"
  region  = local.region
  network = google_compute_network.this.id
}

resource "google_compute_router_nat" "this" {
  project                            = google_project.this.project_id
  name                               = "${var.name_prefix}nat"
  region                             = local.region
  router                             = google_compute_router.this.name
  nat_ip_allocate_option             = "AUTO_ONLY"
  source_subnetwork_ip_ranges_to_nat = "LIST_OF_SUBNETWORKS"

  subnetwork {
    name                    = google_compute_subnetwork.private.id
    source_ip_ranges_to_nat = ["ALL_IP_RANGES"]
  }

  dynamic "subnetwork" {
    for_each = var.isolated_internet_access ? [google_compute_subnetwork.isolated.id] : []
    content {
      name                    = subnetwork.value
      source_ip_ranges_to_nat = ["ALL_IP_RANGES"]
    }
  }

  log_config {
    enable = false
    filter = "ERRORS_ONLY"
  }
}