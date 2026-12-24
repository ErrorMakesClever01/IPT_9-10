output "vpc_id" {
  description = "ID of the learning VPC"
  value       = aws_vpc.this.id
}

output "product_repository_url" {
  description = "Address of the product image repository"
  value       = aws_ecr_repository.product.repository_url
}
