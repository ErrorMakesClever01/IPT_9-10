# envs/dev/terraform.tfvars: dev values. NO secrets in this file (it is committed to git).

region             = "ap-south-1"
project            = "strata"
environment        = "dev"
vpc_cidr           = "10.0.0.0/16"
azs                = ["ap-south-1a", "ap-south-1b"] # 1a = main zone; 1b is required by EKS and RDS (2 zones minimum)
single_nat_gateway = true                           # saves ~USD 0.05/hour vs two NATs

kubernetes_version  = "1.33"
node_instance_types = ["t3.medium"]
node_desired        = 2
node_min            = 2
node_max            = 3

db_instance_class = "db.t3.micro"

# Replace with "<your-ip>/32" and "<jenkins-ip>/32" before apply
eks_public_access_cidrs = ["0.0.0.0/0"]
