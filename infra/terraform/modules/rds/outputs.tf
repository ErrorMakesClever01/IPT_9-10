# modules/rds/outputs.tf

output "endpoint" {
  description = "Hostname the services use as DB_HOST"
  value       = aws_db_instance.this.address
}

output "port" {
  value = aws_db_instance.this.port
}

output "master_secret_arn" {
  description = "Secrets Manager secret holding the admin password (made by RDS)"
  value       = aws_db_instance.this.master_user_secret[0].secret_arn
}
