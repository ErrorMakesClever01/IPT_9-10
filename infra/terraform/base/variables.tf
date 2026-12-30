# Values that differ per account. Copy terraform.tfvars.example to terraform.tfvars and fill it in.
# terraform.tfvars is ignored by Git (it holds your IP).

variable "admin_cidr" {
  description = "Your laptop's public IP as x.x.x.x/32. Only this IP may reach SSH (22) and Jenkins (8080) and the site (8088)."
  type        = string
}

variable "vpc_cidr" {
  type    = string
  default = "10.1.0.0/16"
}

# Every subnet with its range and zone. Range and zone can't be changed in place, so they must match AWS exactly.
variable "subnets" {
  type = map(object({
    cidr   = string
    az     = string
    public = bool
  }))
  default = {
    "vijay-public-1a"     = { cidr = "10.1.1.0/24", az = "ap-south-1a", public = true }
    "vijay-public-1b"     = { cidr = "10.1.3.0/24", az = "ap-south-1b", public = true } # CHECK in AWS
    "vijay-private-db-1a" = { cidr = "10.1.2.0/24", az = "ap-south-1a", public = false }
    "vijay-private-db-1b" = { cidr = "10.1.4.0/24", az = "ap-south-1b", public = false } # CHECK in AWS
  }
}

# Descriptions can't be changed in place either (a change would replace the group), so they must match AWS.
variable "app_sg_description" {
  type    = string
  default = "vijay-app-sg" # CHECK in AWS
}

variable "db_sg_description" {
  type    = string
  default = "vijay-db-sg" # CHECK in AWS
}

variable "db_admin_username" {
  description = "Master user name of strata-db. Not secret, but it must match AWS or RDS would be replaced."
  type        = string
  default     = "postgres" # CHECK in AWS
}

variable "server" {
  description = "Settings of ipt-service-server. ami and key_name only matter when building from nothing."
  type = object({
    instance_type = string
    disk_gb       = number
    key_name      = string
    ami           = string # empty = latest Ubuntu 24.04 (only used when creating new)
  })
  default = {
    instance_type = "t3.small"
    disk_gb       = 20
    key_name      = "ipt-service-server" # CHECK in AWS
    ami           = ""
  }
}

# IDs of what you made by hand. Filled = Terraform takes it over (import). Empty = Terraform creates it new.
variable "existing" {
  type = object({
    vpc              = string
    igw              = string
    public_rt        = string
    subnets          = map(string) # subnet name => subnet-... id
    app_sg           = string
    db_sg            = string
    db_subnet_group  = string # its name, e.g. vijay-db-subnets
    db               = string # its identifier, strata-db
    server           = string # i-...
    jenkins_role     = string # jenkins-ecr-role
    instance_profile = string # usually the same name as the role
  })
  default = {
    vpc             = "", igw = "", public_rt = "", subnets = {}, app_sg = "", db_sg = "",
    db_subnet_group = "", db = "", server = "", jenkins_role = "", instance_profile = ""
  }
}
