# Read by ../eks and ../nightly through terraform_remote_state, so they never search AWS by name.
output "vpc_id" { value = aws_vpc.main.id }
output "public_subnet_ids" { value = local.public_subnet_ids }
output "private_subnet_ids" { value = local.private_subnet_ids }
output "db_sg_id" { value = aws_security_group.db.id }
output "server_instance_id" { value = aws_instance.jenkins.id }
output "jenkins_role_arn" { value = aws_iam_role.jenkins.arn }
output "db_identifier" { value = aws_db_instance.main.identifier }
output "db_endpoint" { value = aws_db_instance.main.address }
