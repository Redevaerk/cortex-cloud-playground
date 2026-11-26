################################################################################
# Binary Authorization
# Gated by var.binary_authorization_enabled. When false, nothing in this file is
# created (GKE enforcement via var.gke_binauthz_enabled then requires it on).
#
# Note: GCP never deletes KMS key rings/keys. Disabling this removes them from
# state only (key versions are scheduled for destruction); re-enabling later
# needs `terraform import` of the key ring and key, or a new name_prefix.
################################################################################

################################################################################
# KMS key used to sign image attestations
################################################################################

resource "google_kms_key_ring" "binauthz" {
  count = var.binary_authorization_enabled ? 1 : 0

  project  = google_project.this.project_id
  name     = "${var.name_prefix}binauthz"
  location = local.region

  depends_on = [google_project_service.this]
}

resource "google_kms_crypto_key" "attestor" {
  count = var.binary_authorization_enabled ? 1 : 0

  name     = "${var.name_prefix}attestor"
  key_ring = google_kms_key_ring.binauthz[0].id
  purpose  = "ASYMMETRIC_SIGN"

  version_template {
    algorithm = "EC_SIGN_P256_SHA256"
  }
}

data "google_kms_crypto_key_version" "attestor" {
  count = var.binary_authorization_enabled ? 1 : 0

  crypto_key = google_kms_crypto_key.attestor[0].id
}

################################################################################
# Attestor
################################################################################

resource "google_container_analysis_note" "attestor" {
  count = var.binary_authorization_enabled ? 1 : 0

  project = google_project.this.project_id
  name    = "${var.name_prefix}attestor-note"

  attestation_authority {
    hint {
      human_readable_name = "${var.name_prefix} image signing attestor"
    }
  }

  depends_on = [google_project_service.this]
}

resource "google_binary_authorization_attestor" "this" {
  count = var.binary_authorization_enabled ? 1 : 0

  project = google_project.this.project_id
  name    = "${var.name_prefix}attestor"

  attestation_authority_note {
    note_reference = google_container_analysis_note.attestor[0].name

    public_keys {
      id = data.google_kms_crypto_key_version.attestor[0].id
      pkix_public_key {
        public_key_pem      = data.google_kms_crypto_key_version.attestor[0].public_key[0].pem
        signature_algorithm = data.google_kms_crypto_key_version.attestor[0].public_key[0].algorithm
      }
    }
  }
}

# Binary Authorization service agent must read attestations on the note.
resource "google_container_analysis_note_iam_member" "binauthz_viewer" {
  count = var.binary_authorization_enabled ? 1 : 0

  project = google_project.this.project_id
  note    = google_container_analysis_note.attestor[0].name
  role    = "roles/containeranalysis.notes.occurrences.viewer"
  member  = "serviceAccount:service-${google_project.this.number}@gcp-sa-binaryauthorization.iam.gserviceaccount.com"
}

################################################################################
# Policy (one per project)
################################################################################

resource "google_binary_authorization_policy" "this" {
  count = var.binary_authorization_enabled ? 1 : 0

  project = google_project.this.project_id

  # Exempt Google-maintained GKE system images.
  global_policy_evaluation_mode = "ENABLE"

  default_admission_rule {
    evaluation_mode         = "REQUIRE_ATTESTATION"
    enforcement_mode        = "ENFORCED_BLOCK_AND_AUDIT_LOG"
    require_attestations_by = [google_binary_authorization_attestor.this[0].name]
  }
}

################################################################################
# Resources gained count: keep existing ones in state instead of recreating.
################################################################################

moved {
  from = google_kms_key_ring.binauthz
  to   = google_kms_key_ring.binauthz[0]
}

moved {
  from = google_kms_crypto_key.attestor
  to   = google_kms_crypto_key.attestor[0]
}

moved {
  from = google_container_analysis_note.attestor
  to   = google_container_analysis_note.attestor[0]
}

moved {
  from = google_binary_authorization_attestor.this
  to   = google_binary_authorization_attestor.this[0]
}

moved {
  from = google_container_analysis_note_iam_member.binauthz_viewer
  to   = google_container_analysis_note_iam_member.binauthz_viewer[0]
}

moved {
  from = google_binary_authorization_policy.this
  to   = google_binary_authorization_policy.this[0]
}
