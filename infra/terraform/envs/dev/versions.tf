# envs/dev/versions.tf: pin Terraform and provider versions so everyone gets the same behaviour.
# terraform init writes the exact versions it picked to .terraform.lock.hcl (commit that file).

terraform {
  required_version = ">= 1.6"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "~> 3.0"
    }
  }
}
