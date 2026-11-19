terraform {
  backend "s3" {
    bucket       = "internal-systems-terraform-state-bucket"
    key          = "CortexCloudPlayground/terraform.tfstate"
    region       = "eu-west-1"
    use_lockfile = true
    assume_role = {
      role_arn = "arn:aws:iam::476488973446:role/PortalAdminRole" # TODO Devia Ser outra Role
    }
  }
  required_version = ">= 1.6.0"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 7.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

provider "google" {
  region = local.region
}
