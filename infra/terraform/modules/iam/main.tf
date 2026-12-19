# modules/iam/main.tf
# IAM for things that are NOT the cluster itself:
#   1. Jenkins role  -> push images to ECR + deploy to EKS (attach to the existing IPT EC2 instance)
#   2. IRSA roles    -> one IAM role per Kubernetes ServiceAccount that needs AWS access:
#        aws-load-balancer-controller (creates the ALB), external-secrets (reads Secrets Manager),
#        fluent-bit (writes logs to CloudWatch)
# Pods never get AWS access keys; they get short-lived credentials through the OIDC provider.

data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

# ===================== 1. Jenkins =====================
resource "aws_iam_role" "jenkins" {
  name = "${var.name}-jenkins-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" } # the Jenkins EC2 instance assumes it
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy" "jenkins" {
  name = "ecr-push-and-eks-describe"
  role = aws_iam_role.jenkins.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "EcrLogin" # docker login to ECR (account-wide action)
        Effect   = "Allow"
        Action   = ["ecr:GetAuthorizationToken"]
        Resource = "*"
      },
      {
        Sid    = "EcrPushPull" # only our strata/* repos
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability", "ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer",
          "ecr:InitiateLayerUpload", "ecr:UploadLayerPart", "ecr:CompleteLayerUpload", "ecr:PutImage",
          "ecr:DescribeImages", "ecr:DescribeRepositories"
        ]
        Resource = var.ecr_repository_arns
      },
      {
        Sid      = "EksKubeconfig" # aws eks update-kubeconfig
        Effect   = "Allow"
        Action   = ["eks:DescribeCluster"]
        Resource = "arn:aws:eks:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:cluster/${var.cluster_name}"
      }
    ]
  })
}

# Attach this instance profile to the Jenkins EC2 (console: Actions > Security > Modify IAM role)
resource "aws_iam_instance_profile" "jenkins" {
  name = "${var.name}-jenkins-profile"
  role = aws_iam_role.jenkins.name
}

# EKS access entry: maps the Jenkins IAM role to a Kubernetes identity...
resource "aws_eks_access_entry" "jenkins" {
  cluster_name  = var.cluster_name
  principal_arn = aws_iam_role.jenkins.arn
}

# ...and lets it edit (deploy) only inside the "strata" namespace
resource "aws_eks_access_policy_association" "jenkins" {
  cluster_name  = var.cluster_name
  principal_arn = aws_iam_role.jenkins.arn
  policy_arn    = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSEditPolicy"
  access_scope {
    type       = "namespace"
    namespaces = [var.app_namespace]
  }
  depends_on = [aws_eks_access_entry.jenkins]
}

# ===================== 2. IRSA roles =====================
# Trust policy: "the ServiceAccount <namespace>/<name> in this cluster may assume this role"
locals {
  irsa = {
    aws-load-balancer-controller = { namespace = "kube-system", sa = "aws-load-balancer-controller" }
    external-secrets             = { namespace = "external-secrets", sa = "external-secrets" }
    fluent-bit                   = { namespace = "amazon-cloudwatch", sa = "fluent-bit" }
  }
}

data "aws_iam_policy_document" "irsa_trust" {
  for_each = local.irsa
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [var.oidc_provider_arn]
    }
    condition {
      test     = "StringEquals"
      variable = "${var.oidc_issuer}:sub"
      values   = ["system:serviceaccount:${each.value.namespace}:${each.value.sa}"]
    }
    condition {
      test     = "StringEquals"
      variable = "${var.oidc_issuer}:aud"
      values   = ["sts.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "irsa" {
  for_each           = local.irsa
  name               = "${var.name}-${each.key}"
  assume_role_policy = data.aws_iam_policy_document.irsa_trust[each.key].json
}

# LB controller: official policy from the aws-load-balancer-controller project (policies/ folder)
resource "aws_iam_role_policy" "lb_controller" {
  name   = "aws-load-balancer-controller"
  role   = aws_iam_role.irsa["aws-load-balancer-controller"].id
  policy = file("${path.module}/policies/aws-load-balancer-controller.json")
}

# External Secrets: read only secrets whose name starts with "strata/"
resource "aws_iam_role_policy" "external_secrets" {
  name = "read-strata-secrets"
  role = aws_iam_role.irsa["external-secrets"].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["secretsmanager:GetSecretValue", "secretsmanager:DescribeSecret"]
      Resource = "arn:aws:secretsmanager:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:secret:${var.name}/*"
    }]
  })
}

# Fluent Bit: AWS-managed policy that allows writing CloudWatch logs
resource "aws_iam_role_policy_attachment" "fluent_bit" {
  role       = aws_iam_role.irsa["fluent-bit"].name
  policy_arn = "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"
}
