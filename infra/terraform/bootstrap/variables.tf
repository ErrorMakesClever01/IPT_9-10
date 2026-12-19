# bootstrap/variables.tf: inputs for the one-time state setup

variable "region" {
  description = "AWS region for the state bucket and lock table"
  type        = string
  default     = "ap-south-1"
}

variable "project" {
  description = "Prefix used in resource names"
  type        = string
  default     = "strata"
}
