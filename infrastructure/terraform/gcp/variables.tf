variable "name_prefix" {
  description = "Prefix applied to every resource name (include the trailing separator). Max 24 chars: project_id = prefix + 6 hex chars, limit 30."
  type        = string
  default     = "cortex-sbx-"

  validation {
    condition     = length(var.name_prefix) <= 24
    error_message = "name_prefix must be at most 24 characters (GCP project_id limit is 30)."
  }
}

variable "gke_enabled" {
  description = "Create (true) or delete (false) the GKE cluster without destroying the rest of the stack."
  type        = bool
  default     = true
}

variable "billing_account" {
  description = "Billing account ID linked to the project (XXXXXX-XXXXXX-XXXXXX)."
  type        = string
}

variable "org_id" {
  description = "Organization ID where the project is created."
  type        = string
}

variable "isolated_internet_access" {
  description = "Temporarily route the isolated subnet through Cloud NAT (e.g. to pull images)."
  type        = bool
  default     = false
}

variable "gke_subnet" {
  description = "Subnet where the GKE cluster is created: public, private or isolated. Changing it recreates the cluster."
  type        = string
  default     = "isolated"

  validation {
    condition     = contains(["public", "private", "isolated"], var.gke_subnet)
    error_message = "gke_subnet must be one of: public, private, isolated."
  }
}

variable "gke_binauthz_enabled" {
  description = "Enforce the project Binary Authorization policy on the GKE cluster."
  type        = bool
  default     = false
}
