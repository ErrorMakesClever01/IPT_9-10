# One repository per service. product is already in the state; user and gateway are taken over; order is new.
locals {
  services = toset(["product", "user", "gateway", "order"])
}

resource "aws_ecr_repository" "repo" {
  for_each = local.services
  name     = "strata/${each.key}"

  # Version tags (v12, a Git commit) can never be overwritten, so what was tested is exactly what runs.
  # Only "latest" may move, because the Docker Compose server still pulls it.
  image_tag_mutability = "IMMUTABLE_WITH_EXCLUSION"
  image_tag_mutability_exclusion_filter {
    filter      = "latest"
    filter_type = "WILDCARD"
  }

  image_scanning_configuration {
    scan_on_push = true # AWS checks every new image for known security problems
  }

  force_delete = false # AWS refuses to delete a repository that still has images
  lifecycle {
    prevent_destroy = true # Terraform refuses too: "terraform destroy" here stops with an error
  }
}

# The old single resource "product" is now repo["product"]: same repository, only a new name in the code.
moved {
  from = aws_ecr_repository.product
  to   = aws_ecr_repository.repo["product"]
}

# user, gateway and order already exist in AWS: take them over, don't create them again.
import {
  for_each = toset(["user", "gateway", "order"])
  to       = aws_ecr_repository.repo[each.key]
  id       = "strata/${each.key}"
}

# Keep storage small and cheap: old images are removed automatically.
resource "aws_ecr_lifecycle_policy" "repo" {
  for_each   = aws_ecr_repository.repo
  repository = each.value.name
  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Remove untagged images (leftovers of rebuilt tags) after 7 days"
        selection    = { tagStatus = "untagged", countType = "sinceImagePushed", countUnit = "days", countNumber = 7 }
        action       = { type = "expire" }
      },
      {
        rulePriority = 2
        description  = "Keep the 20 newest tagged images, enough to roll back many versions"
        selection    = { tagStatus = "any", countType = "imageCountMoreThan", countNumber = 20 }
        action       = { type = "expire" }
      }
    ]
  })
}

output "repository_urls" {
  value = { for k, r in aws_ecr_repository.repo : k => r.repository_url }
}
