# Layer "bootstrap": the first setup that everything else depends on. Run it ONCE, before all other layers.
# It creates only the S3 bucket where Terraform keeps its records (the "state") for every layer.
#
# The bucket can't store its own record before it exists. So the first apply keeps the record on the laptop,
# and then backend.tf.later is renamed to backend.tf and the record moves into the bucket (steps in ../README.md).

terraform {
  required_version = ">= 1.10"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region              = "ap-south-1"
  allowed_account_ids = ["414904928550"] # wrong AWS account = Terraform stops before it does anything
  default_tags {
    tags = { Project = "strata", Owner = "vijay", ManagedBy = "terraform" }
  }
}

resource "aws_s3_bucket" "state" {
  bucket = "strata-tfstate-414904928550" # bucket names are unique in the whole world, so the account number is added
  lifecycle {
    prevent_destroy = true # losing this bucket = Terraform forgets everything it manages
  }
}

# Keep every old version of the state, so a damaged one can be replaced with the version before it
resource "aws_s3_bucket_versioning" "state" {
  bucket = aws_s3_bucket.state.id
  versioning_configuration { status = "Enabled" }
}

# The state can hold private details: nobody can make it public, not even by mistake
resource "aws_s3_bucket_public_access_block" "state" {
  bucket                  = aws_s3_bucket.state.id
  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = true
  restrict_public_buckets = true
}

# Files are stored encrypted. AES256 = keys managed by S3, free (a KMS key would cost about $1 a month)
resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
  bucket = aws_s3_bucket.state.id
  rule {
    apply_server_side_encryption_by_default { sse_algorithm = "AES256" }
  }
}

output "state_bucket" { value = aws_s3_bucket.state.id }
