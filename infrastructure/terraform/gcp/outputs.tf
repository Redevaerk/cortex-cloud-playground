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

output "registry_url" {
  description = "Artifact Registry Docker repository URL (docker push/pull prefix; null when registry_enabled = false)."
  value       = var.registry_enabled ? "${google_artifact_registry_repository.images[0].location}-docker.pkg.dev/${google_project.this.project_id}/${google_artifact_registry_repository.images[0].repository_id}" : null
}
