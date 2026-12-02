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

variable "vpc_flow_logs_enabled" {
  description = "Enable VPC Flow Logs on all subnets (public, private, isolated). Logs go to Cloud Logging and add ingestion cost."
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

variable "binary_authorization_enabled" {
  description = "Create (true) or delete (false) the Binary Authorization resources: KMS key, attestor and project policy."
  type        = bool
  default     = false
}

variable "gke_binauthz_enabled" {
  description = "Enforce the project Binary Authorization policy on the GKE cluster. Requires binary_authorization_enabled = true."
  type        = bool
  default     = false
}

variable "broker_image_enabled" {
  description = "Create (true) or delete (false) the Broker VM image import prerequisites: APIs, Cloud Build IAM and VMDK bucket. The image itself is imported manually."
  type        = bool
  default     = false
}

variable "broker_enabled" {
  description = "Create (true) or delete (false) the Broker VM instance and firewall. Needs the imported image (var.broker_image); turning it off keeps the image."
  type        = bool
  default     = false
}

variable "broker_image" {
  description = "Name of the manually imported Broker VM image. Defaults to \"<name_prefix>broker\"."
  type        = string
  default     = null
}

variable "broker_machine_type" {
  description = "Broker VM machine type: e2-standard-2 for Agent Proxy only, e2-standard-4 for multiple applets."
  type        = string
  default     = "e2-standard-2"
}

variable "broker_allowed_ips" {
  description = "Source CIDRs allowed to reach the Broker VM web console on TCP 4443 (e.g. [\"203.0.113.10/32\"])."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for ip in var.broker_allowed_ips : can(cidrhost(ip, 0))])
    error_message = "broker_allowed_ips entries must be valid CIDRs (use /32 for a single IP)."
  }
}

variable "broker_agent_proxy_port" {
  description = "Port of the Broker VM Agent Proxy (Local Agent Settings applet). Must match the port set in the applet."
  type        = number
  default     = 8888
}

variable "github_actions_enabled" {
  description = "Create (true) or delete (false) the Workload Identity Federation pool, provider and service account used by GitHub Actions to push to the Artifact Registry. Requires registry_enabled = true."
  type        = bool
  default     = false

  validation {
    condition     = !var.github_actions_enabled || var.registry_enabled
    error_message = "github_actions_enabled requires registry_enabled = true."
  }
}

variable "github_repository" {
  description = "GitHub repository (owner/name) allowed to authenticate through Workload Identity Federation."
  type        = string
  default     = "Redevaerk/cortex-cloud-playground"
}

variable "registry_enabled" {
  description = "Create (true) or delete (false) the Artifact Registry Docker repository. Disabling it deletes every image in it."
  type        = bool
  default     = true
}
