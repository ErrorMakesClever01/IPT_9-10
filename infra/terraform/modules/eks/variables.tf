# modules/eks/variables.tf

variable "cluster_name" {
  type = string
}

variable "kubernetes_version" {
  description = "EKS Kubernetes version"
  type        = string
  default     = "1.33"
}

variable "private_subnet_ids" {
  description = "Subnets for the nodes (from module.vpc)"
  type        = list(string)
}

variable "public_access_cidrs" {
  description = "Who may reach the public API endpoint. Narrow to your IP / Jenkins IP in real use."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "node_instance_types" {
  type    = list(string)
  default = ["t3.medium"]
}

variable "node_capacity_type" {
  type    = string
  default = "ON_DEMAND"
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
