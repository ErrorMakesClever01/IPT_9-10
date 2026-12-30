# Layer "base": the things that stay. Network, database, Jenkins server and its role.
# Never destroyed in the evening. The database and server are only STOPPED (by hand or by ../nightly).
terraform {
  required_version = ">= 1.10"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
  # State in S3, not on the laptop: the nightly clean-up and other layers read it, and the laptop can be lost.
  # use_lockfile: two runs at the same time can't both write the state (S3 native locking, no DynamoDB).
  backend "s3" {
    bucket       = "strata-tfstate-414904928550"
    key          = "base/terraform.tfstate"
    region       = "ap-south-1"
    use_lockfile = true
    encrypt      = true
  }
}

provider "aws" {
  region = "ap-south-1"
  default_tags {
    tags = { Project = "strata", Owner = "vijay", ManagedBy = "terraform" } # who owns it, in a shared account
  }
}
