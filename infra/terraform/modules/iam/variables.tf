# modules/iam/variables.tf

variable "name" {
  description = "Name prefix (strata)"
  type        = string
}

variable "cluster_name" {
  type = string
}

variable "app_namespace" {
  description = "Namespace Jenkins is allowed to deploy into"
  type        = string
  default     = "strata"
}

variable "oidc_provider_arn" {
  type = string
}

variable "oidc_issuer" {
  description = "OIDC issuer without https:// (from module.eks)"
  type        = string
}

variable "ecr_repository_arns" {
  type = list(string)
}
