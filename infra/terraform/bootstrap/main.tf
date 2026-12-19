# bootstrap/main.tf
# Run this folder ONCE, with local state, before anything else.
# It creates the two things the real environments need for "remote state":
#   1. an S3 bucket that stores terraform.tfstate (versioned + encrypted + private)
#   2. a DynamoDB table that holds a lock so two people can't apply at the same time

terraform {
  required_version = ">= 1.6"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = var.region
}

# Account ID of whoever runs this, used to make the bucket name unique (S3 names are global)
data "aws_caller_identity" "current" {}

resource "aws_s3_bucket" "tfstate" {
  bucket = "${var.project}-tfstate-${data.aws_caller_identity.current.account_id}"

  # Stop "terraform destroy" from deleting the bucket that holds all our state by accident
  lifecycle {
    prevent_destroy = true
  }
}

# Keep old versions of the state file, so a broken apply can be rolled back
resource "aws_s3_bucket_versioning" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id
  versioning_configuration {
    status = "Enabled"
  }
}

# State can contain secrets (e.g. DB passwords), so encrypt it at rest
resource "aws_s3_bucket_server_side_encryption_configuration" "tfstate" {
  bucket = aws_s3_bucket.tfstate.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# Never let the state bucket become public
resource "aws_s3_bucket_public_access_block" "tfstate" {
  bucket                  = aws_s3_bucket.tfstate.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Lock table: Terraform writes a row with key "LockID" while a plan/apply runs
resource "aws_dynamodb_table" "locks" {
  name         = "terraform-locks"
  billing_mode = "PAY_PER_REQUEST" # no capacity to manage, costs ~0 for a few locks
  hash_key     = "LockID"

  attribute {
    name = "LockID"
    type = "S"
  }
}
