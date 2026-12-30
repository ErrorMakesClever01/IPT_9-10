terraform {
  required_version = ">= 1.10"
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
  backend "s3" {
    bucket       = "strata-tfstate-414904928550"
    key          = "addons/terraform.tfstate"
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

# The cluster made by ../eks (read only here)
data "aws_eks_cluster" "main" {
  name = "strata-eks"
}

# Helm talks to the cluster with a short-lived token from your AWS login (no kubeconfig file needed)
provider "helm" {
  kubernetes = {
    host                   = data.aws_eks_cluster.main.endpoint
    cluster_ca_certificate = base64decode(data.aws_eks_cluster.main.certificate_authority[0].data)
    exec = {
      api_version = "client.authentication.k8s.io/v1beta1"
      command     = "aws"
      args        = ["eks", "get-token", "--cluster-name", "strata-eks", "--region", "ap-south-1"]
    }
  }
}
