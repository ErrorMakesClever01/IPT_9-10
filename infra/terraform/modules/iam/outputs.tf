# modules/iam/outputs.tf

output "jenkins_role_arn" {
  value = aws_iam_role.jenkins.arn
}

output "jenkins_instance_profile" {
  value = aws_iam_instance_profile.jenkins.name
}

output "irsa_role_arns" {
  description = "Put these in the ServiceAccount annotation eks.amazonaws.com/role-arn"
  value       = { for k, r in aws_iam_role.irsa : k => r.arn }
}
