# Layer "addons": cluster add-ons. Apply after ../eks. Destroy BEFORE ../eks (after the Ingress is deleted).
# Installs the AWS Load Balancer Controller: it watches Ingress objects and creates the ALB for them.
# Version from the AWS EKS user guide (Install AWS Load Balancer Controller with Helm): 3.6.3.

# Permissions the controller needs (official policy file, saved next to this file)
resource "aws_iam_policy" "lbc" {
  name   = "AWSLoadBalancerControllerIAMPolicy-strata"
  policy = file("${path.module}/lbc-iam-policy.json")
}

# Role that only pods (through EKS Pod Identity) can use
resource "aws_iam_role" "lbc" {
  name = "strata-aws-load-balancer-controller"
  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Principal = { Service = "pods.eks.amazonaws.com" }, Action = ["sts:AssumeRole", "sts:TagSession"] }]
  })
}

resource "aws_iam_role_policy_attachment" "lbc" {
  role       = aws_iam_role.lbc.name
  policy_arn = aws_iam_policy.lbc.arn
}

# "The pod using service account kube-system/aws-load-balancer-controller gets this role"
resource "aws_eks_pod_identity_association" "lbc" {
  cluster_name    = data.aws_eks_cluster.main.name
  namespace       = "kube-system"
  service_account = "aws-load-balancer-controller"
  role_arn        = aws_iam_role.lbc.arn
}

resource "helm_release" "lbc" {
  name       = "aws-load-balancer-controller"
  repository = "https://aws.github.io/eks-charts"
  chart      = "aws-load-balancer-controller"
  version    = "3.6.3" # fixed version: upgrades are a reviewed change, never automatic
  namespace  = "kube-system"

  set = [
    { name = "clusterName", value = data.aws_eks_cluster.main.name },
    { name = "region", value = "ap-south-1" },
    { name = "vpcId", value = data.aws_eks_cluster.main.vpc_config[0].vpc_id },
    { name = "serviceAccount.create", value = "true" },
    { name = "serviceAccount.name", value = "aws-load-balancer-controller" },
  ]

  depends_on = [aws_eks_pod_identity_association.lbc, aws_iam_role_policy_attachment.lbc]
}
