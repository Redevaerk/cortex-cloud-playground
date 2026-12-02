output "project_id" {
  description = "GCP project ID."
  value       = google_project.this.project_id
}

output "broker_bucket_name" {
  description = "Bucket for the Broker VM VMDK (null when broker_image_enabled = false)."
  value       = var.broker_image_enabled ? google_storage_bucket.broker[0].name : null
}

output "broker_external_ip" {
  description = "Broker VM public IP; web console at https://<ip>:4443 (null when broker_enabled = false)."
  value       = var.broker_enabled ? google_compute_instance.broker[0].network_interface[0].access_config[0].nat_ip : null
}

output "broker_internal_ip" {
  description = "Broker VM static internal IP; Agent Proxy at http://<ip>:<broker_agent_proxy_port> (null when broker_enabled = false)."
  value       = var.broker_enabled ? google_compute_address.broker_internal[0].address : null
}

output "github_workload_identity_provider" {
  description = "Full Workload Identity Provider name for google-github-actions/auth (GitHub secret GCP_WORKLOAD_IDENTITY_PROVIDER; null when github_actions_enabled = false)."
  value       = var.github_actions_enabled ? google_iam_workload_identity_pool_provider.github[0].name : null
}

output "github_service_account" {
  description = "Service account impersonated by GitHub Actions (GitHub secret GCP_SERVICE_ACCOUNT; null when github_actions_enabled = false)."
  value       = var.github_actions_enabled ? google_service_account.github[0].email : null
}

output "registry_url" {
  description = "Artifact Registry Docker repository URL (docker push/pull prefix; null when registry_enabled = false)."
  value       = var.registry_enabled ? "${google_artifact_registry_repository.images[0].location}-docker.pkg.dev/${google_project.this.project_id}/${google_artifact_registry_repository.images[0].repository_id}" : null
}
