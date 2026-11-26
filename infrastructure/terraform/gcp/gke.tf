locals {
  gke_subnets = {
    public   = google_compute_subnetwork.public
    private  = google_compute_subnetwork.private
    isolated = google_compute_subnetwork.isolated
  }
}

resource "google_service_account" "gke_nodes" {
  count = var.gke_enabled ? 1 : 0

  project      = google_project.this.project_id
  account_id   = "${var.name_prefix}gke"
  display_name = "${var.name_prefix} GKE nodes"
}

resource "google_project_iam_member" "gke_nodes" {
  for_each = var.gke_enabled ? toset([
    "roles/container.defaultNodeServiceAccount",
    "roles/artifactregistry.reader",
  ]) : toset([])

  project = google_project.this.project_id
  role    = each.value
  member  = "serviceAccount:${google_service_account.gke_nodes[0].email}"
}

# Zonal Standard cluster: one free zonal cluster management fee per billing account.
resource "google_container_cluster" "this" {
  count = var.gke_enabled ? 1 : 0

  project  = google_project.this.project_id
  name     = "${var.name_prefix}gke"
  location = local.zone

  network    = google_compute_network.this.id
  subnetwork = local.gke_subnets[var.gke_subnet].id

  # Every subnet has its own "pods" / "services" secondary ranges.
  networking_mode = "VPC_NATIVE"
  ip_allocation_policy {
    cluster_secondary_range_name  = "pods"
    services_secondary_range_name = "services"
  }

  # Public subnet: nodes get external IPs (no NAT there).
  # Private/isolated: nodes have no external IP.
  # Control plane endpoint stays public for kubectl in all cases.
  private_cluster_config {
    enable_private_nodes    = var.gke_subnet != "public"
    enable_private_endpoint = false
  }

  # DNS-based control plane endpoint, reachable from anywhere (e.g. Cloud Shell)
  # and authorized by IAM, not source IP:
  #   gcloud container clusters get-credentials <name> --location <zone> --dns-endpoint
  control_plane_endpoints_config {
    dns_endpoint_config {
      allow_external_traffic = true
    }
  }

  release_channel {
    channel = "REGULAR"
  }

  # Enforce the project Binary Authorization policy (binauthz.tf) when enabled.
  binary_authorization {
    evaluation_mode = var.gke_binauthz_enabled ? "PROJECT_SINGLETON_POLICY_ENFORCE" : "DISABLED"
  }

  remove_default_node_pool = true
  initial_node_count       = 1
  deletion_protection      = false

  lifecycle {
    precondition {
      condition     = !var.gke_binauthz_enabled || var.binary_authorization_enabled
      error_message = "gke_binauthz_enabled = true requires binary_authorization_enabled = true."
    }
  }

  depends_on = [google_project_service.this]
}

resource "google_container_node_pool" "spot" {
  count = var.gke_enabled ? 1 : 0

  project    = google_project.this.project_id
  name       = "${var.name_prefix}spot"
  location   = local.zone
  cluster    = google_container_cluster.this[0].name
  node_count = 1

  node_config {
    spot            = true
    machine_type    = "e2-standard-2"
    disk_type       = "pd-standard"
    disk_size_gb    = 100
    service_account = google_service_account.gke_nodes[0].email
    oauth_scopes    = ["https://www.googleapis.com/auth/cloud-platform"]
  }

  management {
    auto_repair  = true
    auto_upgrade = true
  }
}