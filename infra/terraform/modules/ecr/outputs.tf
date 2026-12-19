# modules/ecr/outputs.tf

output "repository_urls" {
  description = "Map of service -> repository URL (<account>.dkr.ecr.<region>.amazonaws.com/strata/<svc>)"
  value       = { for k, r in aws_ecr_repository.this : k => r.repository_url }
}

output "repository_arns" {
  value = [for r in aws_ecr_repository.this : r.arn]
}
