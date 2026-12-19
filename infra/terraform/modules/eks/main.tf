# modules/eks/main.tf
# EKS = AWS runs the Kubernetes control plane; we add a managed node group (EC2 workers).
# Also creates the OIDC provider so pods can get IAM roles (IRSA) without AWS keys.

# ---------- IAM role the control plane uses ----------
resource "aws_iam_role" "cluster" {
  name = "${var.cluster_name}-cluster-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "eks.amazonaws.com" }
      Action    = ["sts:AssumeRole", "sts:TagSession"]
    }]
  })
}

resource "aws_iam_role_policy_attachment" "cluster" {
  role       = aws_iam_role.cluster.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"
}

# ---------- The cluster ----------
resource "aws_eks_cluster" "this" {
  name     = var.cluster_name
  version  = var.kubernetes_version
  role_arn = aws_iam_role.cluster.arn

  access_config {
    authentication_mode                         = "API" # who can use kubectl = EKS access entries (no aws-auth ConfigMap)
    bootstrap_cluster_creator_admin_permissions = true  # whoever runs terraform apply becomes cluster admin
  }

  vpc_config {
    subnet_ids              = var.private_subnet_ids # control plane ENIs + nodes live in private subnets
    endpoint_private_access = true
    endpoint_public_access  = true # so kubectl works from your laptop / Jenkins
    public_access_cidrs     = var.public_access_cidrs
  }

  # Send control plane logs to CloudWatch (small cost; trim the list if you want)
  enabled_cluster_log_types = ["api", "audit", "authenticator"]

  depends_on = [aws_iam_role_policy_attachment.cluster]
}

# ---------- IAM role the worker nodes use ----------
resource "aws_iam_role" "node" {
  name = "${var.cluster_name}-node-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

# Worker basics + pod networking (VPC CNI) + pull images from ECR
resource "aws_iam_role_policy_attachment" "node" {
  for_each = toset([
    "arn:aws:iam::aws:policy/AmazonEKSWorkerNodePolicy",
    "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy",
    "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly",
  ])
  role       = aws_iam_role.node.name
  policy_arn = each.value
}

# ---------- Managed node group (an Auto Scaling group AWS manages for us) ----------
resource "aws_eks_node_group" "default" {
  cluster_name    = aws_eks_cluster.this.name
  node_group_name = "${var.cluster_name}-nodes"
  node_role_arn   = aws_iam_role.node.arn
  subnet_ids      = var.private_subnet_ids
  instance_types  = var.node_instance_types
  capacity_type   = var.node_capacity_type # ON_DEMAND or SPOT (cheaper, can be taken away)

  scaling_config {
    desired_size = var.node_desired
    min_size     = var.node_min
    max_size     = var.node_max
  }

  update_config {
    max_unavailable = 1 # replace one node at a time during upgrades
  }

  labels = { role = "general" }

  # Cluster Autoscaler changes desired_size; don't let terraform fight it
  lifecycle {
    ignore_changes = [scaling_config[0].desired_size]
  }

  depends_on = [aws_iam_role_policy_attachment.node]
}

# ---------- Core add-ons managed by EKS ----------
resource "aws_eks_addon" "this" {
  for_each     = toset(["vpc-cni", "coredns", "kube-proxy"])
  cluster_name = aws_eks_cluster.this.name
  addon_name   = each.key
  # vpc-cni: turn on NetworkPolicy enforcement so k8s/base/networkpolicy.yaml actually works
  configuration_values = each.key == "vpc-cni" ? jsonencode({ enableNetworkPolicy = "true" }) : null
  depends_on           = [aws_eks_node_group.default] # coredns needs nodes to schedule on
}

# ---------- OIDC provider for IRSA ----------
# Lets a Kubernetes ServiceAccount assume an IAM role (used by LB controller, External Secrets, Fluent Bit)
resource "aws_iam_openid_connect_provider" "this" {
  url            = aws_eks_cluster.this.identity[0].oidc[0].issuer
  client_id_list = ["sts.amazonaws.com"]
}
