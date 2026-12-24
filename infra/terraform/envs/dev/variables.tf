# envs/dev/variables.tf: the knobs for this environment. Values live in terraform.tfvars.

variable "region" {
  type    = string
  default = "ap-south-1"
}

variable "project" {
  type    = string
  default = "strata"
}

variable "environment" {
  type    = string
  default = "dev"
}

variable "vpc_cidr" {
  type    = string
  default = "10.0.0.0/16"
}

variable "azs" {
  description = "Availability Zones, main zone first (ap-south-1a). EKS and RDS need 2 zones."
  type        = list(string)
  default     = ["ap-south-1a", "ap-south-1b"]
}

variable "single_nat_gateway" {
  description = "One NAT gateway instead of one per AZ (cheaper for practice)"
  type        = bool
  default     = true
}

variable "kubernetes_version" {
  type    = string
  default = "1.33"
}

variable "eks_public_access_cidrs" {
  description = "IPs allowed to reach the EKS API. Put your own IP/32 and the Jenkins IP/32 here."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "node_instance_types" {
  type    = list(string)
  default = ["t3.medium"]
}

variable "node_desired" {
  type    = number
  default = 2
}

variable "node_min" {
  type    = number
  default = 2
}

variable "node_max" {
  type    = number
  default = 3
}

variable "db_instance_class" {
  type    = string
  default = "db.t3.micro"
}

variable "enable_fluent_bit" {
  type    = bool
  default = true
}
