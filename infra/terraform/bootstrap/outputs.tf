# bootstrap/outputs.tf: copy these values into envs/dev/backend.tf

output "state_bucket" {
  description = "S3 bucket name for remote state"
  value       = aws_s3_bucket.tfstate.bucket
}

output "lock_table" {
  description = "DynamoDB table name for state locking"
  value       = aws_dynamodb_table.locks.name
}
