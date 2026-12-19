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

variable "az_count" {
  description = "How many Availability Zones to use"
  type        = number
  default     = 2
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
