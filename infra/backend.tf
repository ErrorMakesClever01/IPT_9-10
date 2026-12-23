terraform {
  backend "s3" {
    bucket       = "strata-kamesh-tfstate-414904928550"
    key          = "vpc/terraform.tfstate"
    region       = "ap-south-1"
    use_lockfile = true
  }
}
