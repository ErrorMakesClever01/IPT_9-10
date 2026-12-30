# Layer "nightly": the 12 AM safety clean-up, run inside AWS (your laptop and the Jenkins server may be off).
# Deletes what costs money and can be rebuilt (load balancer, add-ons, cluster). Only STOPS the server and database.
# Never touches ECR, the network, or anything that isn't yours.
terraform {
  required_version = ">= 1.10"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
  backend "s3" {
    bucket       = "strata-tfstate-414904928550"
    key          = "nightly/terraform.tfstate"
    region       = "ap-south-1"
    use_lockfile = true
    encrypt      = true
  }
}

provider "aws" {
  region = "ap-south-1"
  default_tags {
    tags = { Project = "strata", Owner = "vijay", ManagedBy = "terraform" }
  }
}

data "aws_caller_identity" "me" {}

data "terraform_remote_state" "base" {
  backend = "s3"
  config = {
    bucket = "strata-tfstate-414904928550"
    key    = "base/terraform.tfstate"
    region = "ap-south-1"
  }
}
