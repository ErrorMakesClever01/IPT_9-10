# modules/vpc/variables.tf

variable "name" {
  description = "Name prefix for all VPC resources"
  type        = string
}

variable "cidr" {
  description = "VPC CIDR block"
  type        = string
  default     = "10.0.0.0/16"
}

variable "azs" {
  description = "Availability Zones to use, main zone first. EKS and RDS need at least 2."
  type        = list(string)
  default     = ["ap-south-1a", "ap-south-1b"]

  validation {
    condition     = length(var.azs) >= 2
    error_message = "EKS and the RDS subnet group need subnets in at least 2 Availability Zones."
  }
}

variable "single_nat_gateway" {
  description = "true = one NAT gateway for all AZs (cheaper), false = one per AZ"
  type        = bool
  default     = true
}

variable "cluster_name" {
  description = "EKS cluster name, used in the subnet tags the LB controller looks for"
  type        = string
}
