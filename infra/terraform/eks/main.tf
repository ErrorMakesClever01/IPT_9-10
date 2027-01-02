# Layer "eks": the Kubernetes cluster and its node (size and number: variables.tf). Created when you start, destroyed every evening.
# Uses ../base (network) but changes nothing there, and has no link to ../ecr: destroying it never touches images.
# PAID: about USD 0.18/h for this layer (EKS 0.10 + 3 x t3.small 0.067 + 3 public IPs 0.015). Destroyed at 12 AM by ../nightly if you forget.

# The network comes from the base layer's outputs (no searching AWS by name).
data "terraform_remote_state" "base" {
  backend = "s3"
  config = {
    bucket = "strata-tfstate-414904928550"
    key    = "base/terraform.tfstate"
    region = "ap-south-1"
  }
}

locals {
  public_subnet_ids = data.terraform_remote_state.base.outputs.public_subnet_ids
}

resource "aws_iam_role" "cluster" {
  name = "strata-eks-cluster-role"
  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Principal = { Service = "eks.amazonaws.com" }, Action = ["sts:AssumeRole", "sts:TagSession"] }]
  })
}

resource "aws_iam_role_policy_attachment" "cluster" {
  role       = aws_iam_role.cluster.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"
}

resource "aws_eks_cluster" "main" {
  name     = "strata-eks"
  version  = "1.36"
  role_arn = aws_iam_role.cluster.arn

  access_config {
    authentication_mode                         = "API"
    bootstrap_cluster_creator_admin_permissions = true
  }

  vpc_config {
    subnet_ids = local.public_subnet_ids
  }

  depends_on = [aws_iam_role_policy_attachment.cluster]
}

resource "aws_iam_role" "node" {
  name = "strata-eks-node-role"
  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Principal = { Service = "ec2.amazonaws.com" }, Action = "sts:AssumeRole" }]
  })
}

resource "aws_iam_role_policy_attachment" "node" {
  for_each = toset([
    "arn:aws:iam::aws:policy/AmazonEKSWorkerNodePolicy",
    "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy",
    "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly",
  ])
  role       = aws_iam_role.node.name
  policy_arn = each.value
}

# With 2 or more nodes they are spread over the 2 zones: if one node or zone fails, the second copy of each app keeps running.
# With 1 node both subnets stay listed too: EKS needs two zones, and a replacement node may start in either of them.
resource "aws_eks_node_group" "main" {
  cluster_name    = aws_eks_cluster.main.name
  node_group_name = "strata-eks-nodes"
  node_role_arn   = aws_iam_role.node.arn
  subnet_ids      = local.public_subnet_ids
  instance_types  = [var.nodes.type]

  scaling_config {
    desired_size = var.nodes.count
    min_size     = var.nodes.count
    max_size     = var.nodes.count + 1 # room for one extra node during an upgrade
  }

  update_config {
    max_unavailable = 1 # an upgrade starts a new node first, then removes the old one
  }

  depends_on = [aws_iam_role_policy_attachment.node]
}

# Lets pods get their own AWS permissions (used by the load balancer controller) without keys
resource "aws_eks_addon" "pod_identity" {
  cluster_name = aws_eks_cluster.main.name
  addon_name   = "eks-pod-identity-agent"
  depends_on   = [aws_eks_node_group.main]
}

# Database access: ../base already allows 5432 from the public subnets, so the cluster needs no rule of its own.

output "kubeconfig_command" {
  value = "aws eks update-kubeconfig --region ap-south-1 --name ${aws_eks_cluster.main.name}"
}
