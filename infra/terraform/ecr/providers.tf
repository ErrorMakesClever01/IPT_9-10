# Layer "ecr": the four image repositories. Permanent: images are never deleted with the cluster.
# Nothing in ../eks depends on this layer, and this layer depends on nothing.
terraform {
  required_version = ">= 1.10"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
  # Tomorrow's first step moves the current local state here: terraform init -migrate-state (see ../README.md).
  backend "s3" {
    bucket       = "strata-tfstate-414904928550"
    key          = "ecr/terraform.tfstate"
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
