# envs/dev/backend.tf: where Terraform keeps the state for the dev environment.
# The bucket and table are made by ../../bootstrap. Replace <ACCOUNT_ID> with your 12-digit account ID.
# (Backend blocks can't use variables, so the value is written out here.)

terraform {
  backend "s3" {
    bucket         = "strata-tfstate-<ACCOUNT_ID>"
    key            = "dev/terraform.tfstate" # one key per environment (prod/ would use prod/...)
    region         = "ap-south-1"
    dynamodb_table = "terraform-locks" # classic locking. Terraform 1.10+: use_lockfile = true instead
    encrypt        = true
  }
}
