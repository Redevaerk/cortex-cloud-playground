################################################################################
# KMS key used to sign image attestations
################################################################################

resource "google_kms_key_ring" "binauthz" {
  project  = google_project.this.project_id
  name     = "${var.name_prefix}binauthz"
  location = local.region

  depends_on = [google_project_service.this]
}

resource "google_kms_crypto_key" "attestor" {
  name     = "${var.name_prefix}attestor"
  key_ring = google_kms_key_ring.binauthz.id
  purpose  = "ASYMMETRIC_SIGN"

  version_template {
    algorithm = "EC_SIGN_P256_SHA256"
  }
}

data "google_kms_crypto_key_version" "attestor" {
  crypto_key = google_kms_crypto_key.attestor.id
}

################################################################################
# Attestor
################################################################################

resource "google_container_analysis_note" "attestor" {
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
  project = google_project.this.project_id
  name    = "${var.name_prefix}attestor"

  attestation_authority_note {
    note_reference = google_container_analysis_note.attestor.name

    public_keys {
      id = data.google_kms_crypto_key_version.attestor.id
      pkix_public_key {
        public_key_pem      = data.google_kms_crypto_key_version.attestor.public_key[0].pem
        signature_algorithm = data.google_kms_crypto_key_version.attestor.public_key[0].algorithm
      }
    }
  }
}

# Binary Authorization service agent must read attestations on the note.
resource "google_container_analysis_note_iam_member" "binauthz_viewer" {
  project = google_project.this.project_id
  note    = google_container_analysis_note.attestor.name
  role    = "roles/containeranalysis.notes.occurrences.viewer"
  member  = "serviceAccount:service-${google_project.this.number}@gcp-sa-binaryauthorization.iam.gserviceaccount.com"
}

################################################################################
# Policy (one per project)
################################################################################

resource "google_binary_authorization_policy" "this" {
  project = google_project.this.project_id

  # Exempt Google-maintained GKE system images.
  global_policy_evaluation_mode = "ENABLE"

  default_admission_rule {
    evaluation_mode         = "REQUIRE_ATTESTATION"
    enforcement_mode        = "ENFORCED_BLOCK_AND_AUDIT_LOG"
    require_attestations_by = [google_binary_authorization_attestor.this.name]
  }
}
