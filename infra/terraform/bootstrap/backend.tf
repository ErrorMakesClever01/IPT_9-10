# Terraform ignores this file until it is renamed to backend.tf. Do that AFTER the first apply made the bucket,
# then run "terraform init -migrate-state": the record moves from the laptop into the bucket.
terraform {
  backend "s3" {
    bucket       = "strata-tfstate-414904928550"
    key          = "bootstrap/terraform.tfstate"
    region       = "ap-south-1"
    use_lockfile = true # two people can't write the state at the same time
    encrypt      = true
  }
}
