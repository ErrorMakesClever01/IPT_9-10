terraform {
  required_version = ">= 1.10"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
  # State in S3: the nightly clean-up in AWS runs "terraform destroy" on this same state, so the next
  # morning's apply knows the cluster is gone. use_lockfile stops two runs writing at once.
  backend "s3" {
    bucket       = "strata-tfstate-414904928550"
    key          = "eks/terraform.tfstate"
    region       = "ap-south-1"
    use_lockfile = true
    encrypt      = true
  }
}

provider "aws" {
  region = "ap-south-1"
  default_tags {
    tags = { Project = "strata", Owner = "vijay", ManagedBy = "terraform" } # every resource says who owns it
  }
}
