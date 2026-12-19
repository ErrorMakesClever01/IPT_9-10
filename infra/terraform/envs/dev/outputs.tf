# envs/dev/outputs.tf: values you need after apply (terraform output <name>)

output "cluster_name" {
  value = module.eks.cluster_name
}

output "kubeconfig_command" {
  description = "Run this to point kubectl at the new cluster"
  value       = "aws eks update-kubeconfig --region ${var.region} --name ${module.eks.cluster_name}"
}

output "ecr_repo_urls" {
  value = module.ecr.repository_urls
}

output "rds_endpoint" {
  description = "Put this in k8s/overlays/dev (db ExternalName Service)"
  value       = module.rds.endpoint
}

output "rds_master_secret_arn" {
  value = module.rds.master_secret_arn
}

output "jenkins_instance_profile" {
  description = "Attach to the Jenkins EC2 instance"
  value       = module.iam.jenkins_instance_profile
}

output "irsa_role_arns" {
  value = module.iam.irsa_role_arns
}
