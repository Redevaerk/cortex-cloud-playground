################################################################################
# Broker VM (Cortex Cloud)
# https://cortex-docs.paloaltonetworks.com/cortex-cloud-runtime-security/data-management/broker-vm/set-up-and-configure-broker-vm/broker-vm-image-installations/set-up-broker-vm-on-google-cloud-platform-gcp
#
# Two independent toggles:
#   var.broker_image_enabled -> import prerequisites: APIs, IAM, VMDK bucket
#   var.broker_enabled       -> instance and firewall (needs the image)
# The image itself is imported manually and is never deleted by Terraform.
################################################################################

# Cloud Build is used only by the VMDK image import, so it is disabled again
# when the image is removed. Storage is left enabled on destroy because
# other services may rely on it.
resource "google_project_service" "broker" {
  for_each = var.broker_image_enabled ? {
    "storage.googleapis.com"    = false
    "cloudbuild.googleapis.com" = true
  } : {}

  project            = google_project.this.project_id
  service            = each.key
  disable_on_destroy = each.value
}

################################################################################
# IAM for the image import (Cloud Build)
################################################################################

# Docs: "Cloud Build service account must have compute.admin and
# iam.serviceAccountUser roles". In projects created after mid-2024 Cloud Build
# runs builds as the Compute Engine default service account, not the legacy
# <number>@cloudbuild.gserviceaccount.com. Check with:
#   gcloud builds get-default-service-account --project <project-id>
#
# storage.admin is not in the docs: the legacy Cloud Build SA got storage access
# implicitly, the Compute default SA does not (no automatic Editor grant). The
# import needs it to read/delete in the daisy scratch bucket
# (<project>-daisy-bkt-<region>) and to read the VMDK bucket.
locals {
  broker_cloudbuild_sa = "serviceAccount:${google_project.this.number}-compute@developer.gserviceaccount.com"
}

resource "google_project_iam_member" "broker_cloudbuild" {
  for_each = var.broker_image_enabled ? toset([
    "roles/compute.admin",
    "roles/iam.serviceAccountUser",
    "roles/storage.admin",
  ]) : toset([])

  project = google_project.this.project_id
  role    = each.value
  member  = local.broker_cloudbuild_sa

  depends_on = [google_project_service.this, google_project_service.broker]
}

################################################################################
# Bucket for the Broker VM VMDK image
################################################################################

resource "google_storage_bucket" "broker" {
  count = var.broker_image_enabled ? 1 : 0

  project                     = google_project.this.project_id
  name                        = "${google_project.this.project_id}-broker-vms"
  location                    = local.region
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = true # delete uploaded VMDKs when the image is disabled

  depends_on = [google_project_service.broker]
}

################################################################################
# Image (uploaded and imported manually, outside Terraform)
################################################################################

# The VMDK upload (~10 GB) and the image import (deprecated gcloud tool, Cloud
# Build, 10 min to 2 h, needs > 512 GB SSD quota) are one-off operations, so
# they run by hand: see README.md.
# Terraform only reads the resulting image.
locals {
  broker_image = coalesce(var.broker_image, "${var.name_prefix}broker")
}

data "google_compute_image" "broker" {
  count = var.broker_enabled ? 1 : 0

  project = google_project.this.project_id
  name    = local.broker_image
}

# Image name stays the same on re-import; tracking its unique id forces a new
# VM when the image is replaced.
resource "terraform_data" "broker_image_id" {
  count = var.broker_enabled ? 1 : 0
  input = data.google_compute_image.broker[0].image_id
}

################################################################################
# Instance
################################################################################

# Static internal IP: agents point their proxy setting at it, so it must not
# change when the VM is recreated. Host .2 = first usable IP of the subnet.
resource "google_compute_address" "broker_internal" {
  count = var.broker_enabled ? 1 : 0

  project      = google_project.this.project_id
  name         = "${var.name_prefix}broker-internal"
  region       = local.region
  address_type = "INTERNAL"
  subnetwork   = google_compute_subnetwork.public.id
  address      = cidrhost(google_compute_subnetwork.public.ip_cidr_range, 2)
}

# Public subnet + ephemeral external IP: the web console (TCP 4443) is reached
# directly from var.broker_allowed_ips.
resource "google_compute_instance" "broker" {
  count = var.broker_enabled ? 1 : 0

  project      = google_project.this.project_id
  name         = "${var.name_prefix}broker"
  zone         = local.zone
  machine_type = var.broker_machine_type

  boot_disk {
    initialize_params {
      image = data.google_compute_image.broker[0].self_link
      # pd-standard: pd-balanced/pd-ssd count against SSD_TOTAL_GB (250 GB
      # default) and the broker disk is 512 GB.
      type = "pd-standard"
    }
  }

  tags = ["broker-vm"]

  network_interface {
    subnetwork = google_compute_subnetwork.public.id
    network_ip = google_compute_address.broker_internal[0].address
    access_config {}
  }

  lifecycle {
    replace_triggered_by = [terraform_data.broker_image_id]
  }

  depends_on = [google_project_service.this]
}

################################################################################
# Firewall: web console on TCP 4443
################################################################################

# As per the docs: ingress, all instances in the network, TCP 4443.
# Source restricted to var.broker_allowed_ips instead of 0.0.0.0/0.
resource "google_compute_firewall" "broker_console" {
  count = var.broker_enabled ? 1 : 0

  project       = google_project.this.project_id
  name          = "${var.name_prefix}broker-console"
  network       = google_compute_network.this.id
  direction     = "INGRESS"
  source_ranges = var.broker_allowed_ips

  allow {
    protocol = "tcp"
    ports    = ["4443"]
  }

  lifecycle {
    precondition {
      condition     = length(var.broker_allowed_ips) > 0
      error_message = "broker_allowed_ips must contain at least one CIDR when broker_enabled = true."
    }
  }
}

################################################################################
# Firewall: Agent Proxy (Local Agent Settings applet)
################################################################################

# Agents in the GKE subnet (no internet) reach the Cortex tenant through the
# broker's Agent Proxy. VPC-native pods keep their pod IP towards 10.x, so both
# the node range and the "pods" secondary range are allowed.
locals {
  broker_agent_proxy_sources = concat(
    [local.gke_subnets[var.gke_subnet].ip_cidr_range],
    [for r in local.gke_subnets[var.gke_subnet].secondary_ip_range : r.ip_cidr_range if r.range_name == "pods"],
  )
}

resource "google_compute_firewall" "broker_agent_proxy" {
  count = var.broker_enabled ? 1 : 0

  project       = google_project.this.project_id
  name          = "${var.name_prefix}broker-agent-proxy"
  network       = google_compute_network.this.id
  direction     = "INGRESS"
  source_ranges = local.broker_agent_proxy_sources
  target_tags   = ["broker-vm"]

  allow {
    protocol = "tcp"
    ports    = [tostring(var.broker_agent_proxy_port)]
  }
}
