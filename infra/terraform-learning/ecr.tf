import {
  to = aws_ecr_repository.product
  id = "strata/product"
}

resource "aws_ecr_repository" "product" {
  name                 = "strata/product"
  image_tag_mutability = "MUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }

  lifecycle {
    prevent_destroy = true
  }
}
