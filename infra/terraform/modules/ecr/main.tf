# modules/ecr/main.tf
# One ECR repository per service: strata/gateway, strata/user, strata/product, strata/order.
# Jenkins pushes <repo>:v<BUILD_NUMBER>, the EKS nodes pull from here.

resource "aws_ecr_repository" "this" {
  for_each             = toset(var.repositories) # one resource per name in the list
  name                 = "${var.prefix}/${each.key}"
  image_tag_mutability = "MUTABLE" # "latest" gets overwritten; v<build> tags are unique anyway
  force_delete         = var.force_delete

  image_scanning_configuration {
    scan_on_push = true # basic vulnerability scan on every push
  }
}

# Keep only the newest N images so storage doesn't grow forever
resource "aws_ecr_lifecycle_policy" "this" {
  for_each   = aws_ecr_repository.this
  repository = each.value.name
  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Keep last ${var.keep_images} images"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = var.keep_images
      }
      action = { type = "expire" }
    }]
  })
}
