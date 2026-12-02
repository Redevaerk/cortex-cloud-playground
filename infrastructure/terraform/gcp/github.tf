################################################################################
# GitHub Actions: Workload Identity Federation
# Lets workflows of var.github_repository impersonate a service account that can
# push images, signatures and attestations to the Artifact Registry repository.
# No JSON keys. Gated by var.github_actions_enabled; needs registry_enabled.
################################################################################

resource "google_project_service" "github" {
  for_each = var.github_actions_enabled ? toset([
    "iam.googleapis.com",
    "iamcredentials.googleapis.com",
    "sts.googleapis.com",
  ]) : toset([])

  project            = google_project.this.project_id
  service            = each.value
  disable_on_destroy = false
}

resource "google_iam_workload_identity_pool" "github" {
  count = var.github_actions_enabled ? 1 : 0

  project                   = google_project.this.project_id
  workload_identity_pool_id = "${var.name_prefix}github"
  display_name              = "GitHub Actions"

  depends_on = [google_project_service.github]
}

resource "google_iam_workload_identity_pool_provider" "github" {
  count = var.github_actions_enabled ? 1 : 0

  project                            = google_project.this.project_id
  workload_identity_pool_id          = google_iam_workload_identity_pool.github[0].workload_identity_pool_id
  workload_identity_pool_provider_id = "github"
  display_name                       = "GitHub OIDC"

  attribute_mapping = {
    "google.subject"       = "assertion.sub"
    "attribute.repository" = "assertion.repository"
    "attribute.ref"        = "assertion.ref"
  }

  # Only tokens issued for this repository are accepted.
  attribute_condition = "assertion.repository == \"${var.github_repository}\""

  oidc {
    issuer_uri = "https://token.actions.githubusercontent.com"
  }
}

resource "google_service_account" "github" {
  count = var.github_actions_enabled ? 1 : 0

  project      = google_project.this.project_id
  account_id   = "${var.name_prefix}gha"
  display_name = "GitHub Actions (${var.github_repository})"

  depends_on = [google_project_service.github]
}

resource "google_service_account_iam_member" "github_wif" {
  count = var.github_actions_enabled ? 1 : 0

  service_account_id = google_service_account.github[0].name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/${google_iam_workload_identity_pool.github[0].name}/attribute.repository/${var.github_repository}"
}

# Push images and the .sig/.att entries written by `cortexcli attest sign --upload`.
resource "google_artifact_registry_repository_iam_member" "github_writer" {
  count = var.github_actions_enabled ? 1 : 0

  project    = google_project.this.project_id
  location   = google_artifact_registry_repository.images[0].location
  repository = google_artifact_registry_repository.images[0].name
  role       = "roles/artifactregistry.writer"
  member     = "serviceAccount:${google_service_account.github[0].email}"
}
