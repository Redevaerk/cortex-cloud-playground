################################################################################
# Artifact Registry
# GKE nodes in the isolated subnet have no internet: images are mirrored here
# from Cloud Shell and pulled via Private Google Access (nodes already have
# roles/artifactregistry.reader). Gated by var.registry_enabled; disabling it
# deletes the repository and every image in it.
################################################################################

resource "google_artifact_registry_repository" "images" {
  count = var.registry_enabled ? 1 : 0

  project       = google_project.this.project_id
  location      = local.region
  repository_id = "${var.name_prefix}images"
  format        = "DOCKER"

  depends_on = [google_project_service.this]
}

# Resource gained count: keep the existing repository (and its images) in state.
moved {
  from = google_artifact_registry_repository.images
  to   = google_artifact_registry_repository.images[0]
}
