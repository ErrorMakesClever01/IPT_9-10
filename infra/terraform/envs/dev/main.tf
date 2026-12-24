# envs/dev/main.tf: wires the modules together with the dev values.
# The modules say HOW to build each part; this file says WHICH values to use.

locals {
  name         = var.project          # strata
  cluster_name = "${var.project}-eks" # strata-eks
  services     = ["gateway", "user", "product", "order"]
}

# 1. Network: VPC, public/private/db subnets, IGW, NAT
module "vpc" {
  source             = "../../modules/vpc"
  name               = local.name
  cidr               = var.vpc_cidr
  azs                = var.azs # ["ap-south-1a", "ap-south-1b"] from terraform.tfvars
  single_nat_gateway = var.single_nat_gateway
  cluster_name       = local.cluster_name
}

# 2. Container registry: strata/gateway, strata/user, strata/product, strata/order
module "ecr" {
  source       = "../../modules/ecr"
  prefix       = local.name
  repositories = local.services
  keep_images  = 10
}

# 3. Kubernetes cluster + node group + OIDC provider
module "eks" {
  source              = "../../modules/eks"
  cluster_name        = local.cluster_name
  kubernetes_version  = var.kubernetes_version
  private_subnet_ids  = module.vpc.private_subnet_ids
  public_access_cidrs = var.eks_public_access_cidrs
  node_instance_types = var.node_instance_types
  node_desired        = var.node_desired
  node_min            = var.node_min
  node_max            = var.node_max
}

# 4. Database: RDS PostgreSQL 16, reachable only from the EKS nodes
module "rds" {
  source                     = "../../modules/rds"
  name                       = local.name
  vpc_id                     = module.vpc.vpc_id
  db_subnet_ids              = module.vpc.db_subnet_ids
  allowed_security_group_ids = [module.eks.cluster_security_group_id]
  instance_class             = var.db_instance_class
  multi_az                   = false
}

# 5. IAM: Jenkins role + IRSA roles for the add-ons
module "iam" {
  source              = "../../modules/iam"
  name                = local.name
  cluster_name        = module.eks.cluster_name
  oidc_provider_arn   = module.eks.oidc_provider_arn
  oidc_issuer         = module.eks.oidc_issuer
  ecr_repository_arns = module.ecr.repository_arns
}

# 6. Empty secrets for each service's DB login. Terraform makes the "box", you put the value in by hand:
#    aws secretsmanager put-secret-value --secret-id strata/product-db \
#      --secret-string '{"username":"product_svc","password":"<choose-one>"}'
#    External Secrets then copies it into a Kubernetes Secret (k8s/base/external-secrets.yaml).
#    The password never appears in Terraform code or state.
resource "aws_secretsmanager_secret" "service_db" {
  for_each                = toset(["user", "product", "order"])
  name                    = "${local.name}/${each.key}-db"
  description             = "DB login for the ${each.key} service (username + password JSON)"
  recovery_window_in_days = 0 # dev: delete immediately on destroy so the name can be reused
}
