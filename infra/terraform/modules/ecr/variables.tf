# modules/ecr/variables.tf

variable "prefix" {
  description = "Repository name prefix, e.g. strata -> strata/product"
  type        = string
}

variable "repositories" {
  description = "Service names that get a repository"
  type        = list(string)
}

variable "keep_images" {
  description = "How many images to keep per repository"
  type        = number
  default     = 10
}

variable "force_delete" {
  description = "Allow terraform destroy to delete repositories that still contain images (handy in dev)"
  type        = bool
  default     = true
}
