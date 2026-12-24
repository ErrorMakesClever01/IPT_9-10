# The 4 strata/* repositories already exist, so we only READ them (data), never create them.
# Nothing here is managed, so it can't clash with the strata/product import in terraform-learning.
data "aws_ecr_repository" "repo" {
  for_each = toset(["gateway", "user", "product", "order"])
  name     = "strata/${each.key}"
}

output "repo_urls" {
  value = { for k, r in data.aws_ecr_repository.repo : k => r.repository_url }
}
