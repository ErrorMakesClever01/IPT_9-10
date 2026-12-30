# Who may use the cluster besides you. Recreated with every cluster, removed by terraform destroy.

# Jenkins (server role jenkins-ecr-role, from ../base): edit rights ONLY in the four app namespaces.
# It can roll out new versions there, but can't change the cluster, kube-system or anything else.
resource "aws_eks_access_entry" "jenkins" {
  cluster_name  = aws_eks_cluster.main.name
  principal_arn = data.terraform_remote_state.base.outputs.jenkins_role_arn
}

resource "aws_eks_access_policy_association" "jenkins" {
  cluster_name  = aws_eks_cluster.main.name
  principal_arn = aws_eks_access_entry.jenkins.principal_arn
  policy_arn    = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSEditPolicy"

  access_scope {
    type       = "namespace"
    namespaces = ["gateway", "product", "user", "order"]
  }
}

# The nightly clean-up (../nightly) must delete the Ingress and the add-ons before the cluster goes,
# so its role gets admin rights on the cluster. Apply ../nightly before this layer (the role must exist).
data "aws_iam_role" "cleanup" {
  name = "strata-nightly-cleanup"
}

resource "aws_eks_access_entry" "cleanup" {
  cluster_name  = aws_eks_cluster.main.name
  principal_arn = data.aws_iam_role.cleanup.arn
}

resource "aws_eks_access_policy_association" "cleanup" {
  cluster_name  = aws_eks_cluster.main.name
  principal_arn = aws_eks_access_entry.cleanup.principal_arn
  policy_arn    = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"
  access_scope { type = "cluster" }
}
