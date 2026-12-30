# Least privilege: each role can do only its own job, and only on resources named strata-eks / ours.

# Scheduler may only start this one job.
resource "aws_iam_role" "scheduler" {
  name = "strata-nightly-scheduler"
  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Principal = { Service = "scheduler.amazonaws.com" }, Action = "sts:AssumeRole" }]
  })
}

resource "aws_iam_role_policy" "scheduler" {
  name = "start-cleanup"
  role = aws_iam_role.scheduler.id
  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Action = "codebuild:StartBuild", Resource = aws_codebuild_project.cleanup.arn }]
  })
}

# The job's role. Its name is fixed because ../eks gives it admin rights inside the cluster.
resource "aws_iam_role" "cleanup" {
  name = "strata-nightly-cleanup"
  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Principal = { Service = "codebuild.amazonaws.com" }, Action = "sts:AssumeRole" }]
  })
}

resource "aws_iam_role_policy" "cleanup" {
  name = "cleanup"
  role = aws_iam_role.cleanup.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "Logs"
        Effect   = "Allow"
        Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
        Resource = "${aws_cloudwatch_log_group.cleanup.arn}:*"
      },
      {
        Sid      = "StateAndCode" # read code, read/write only the eks and addons states (+ their lock files)
        Effect   = "Allow"
        Action   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
        Resource = ["arn:aws:s3:::${local.bucket}/eks/*", "arn:aws:s3:::${local.bucket}/addons/*"]
      },
      {
        Sid      = "ReadOnlyObjects"
        Effect   = "Allow"
        Action   = ["s3:GetObject"]
        Resource = ["arn:aws:s3:::${local.bucket}/nightly-code/*", "arn:aws:s3:::${local.bucket}/base/*"]
      },
      { Sid = "ListBucket", Effect = "Allow", Action = ["s3:ListBucket"], Resource = "arn:aws:s3:::${local.bucket}" },
      {
        Sid      = "SkipSwitch"
        Effect   = "Allow"
        Action   = ["ssm:GetParameter", "ssm:PutParameter"]
        Resource = aws_ssm_parameter.skip.arn
      },
      {
        Sid    = "DeleteOurCluster" # only strata-eks and things inside it
        Effect = "Allow"
        Action = ["eks:*"]
        Resource = [
          local.cluster_arn,
          "arn:aws:eks:ap-south-1:${local.account}:nodegroup/strata-eks/*",
          "arn:aws:eks:ap-south-1:${local.account}:addon/strata-eks/*",
          "arn:aws:eks:ap-south-1:${local.account}:access-entry/strata-eks/*",
          "arn:aws:eks:ap-south-1:${local.account}:podidentityassociation/strata-eks/*",
        ]
      },
      {
        Sid    = "DeleteClusterRoles" # only the roles and policy that ../eks and ../addons create
        Effect = "Allow"
        Action = [
          "iam:GetRole", "iam:DeleteRole", "iam:ListRolePolicies", "iam:ListAttachedRolePolicies",
          "iam:GetRolePolicy", "iam:DeleteRolePolicy", "iam:DetachRolePolicy", "iam:ListInstanceProfilesForRole",
          "iam:GetPolicy", "iam:GetPolicyVersion", "iam:ListPolicyVersions", "iam:DeletePolicy", "iam:DeletePolicyVersion",
        ]
        Resource = [
          "arn:aws:iam::${local.account}:role/strata-eks-cluster-role",
          "arn:aws:iam::${local.account}:role/strata-eks-node-role",
          "arn:aws:iam::${local.account}:role/strata-aws-load-balancer-controller",
          "arn:aws:iam::${local.account}:role/strata-nightly-cleanup", # read by ../eks (data source)
          "arn:aws:iam::${local.account}:policy/AWSLoadBalancerControllerIAMPolicy-strata",
        ]
      },
      {
        Sid      = "ReadOnlyLookups" # Describe calls have no resource-level limits
        Effect   = "Allow"
        Action   = ["ec2:Describe*", "elasticloadbalancing:Describe*", "tag:GetResources", "rds:DescribeDBInstances", "sts:GetCallerIdentity"]
        Resource = "*"
      },
      {
        Sid      = "StopOurServer" # stop only, never terminate; only ipt-service-server
        Effect   = "Allow"
        Action   = ["ec2:StopInstances"]
        Resource = "arn:aws:ec2:ap-south-1:${local.account}:instance/${local.instance_id}"
      },
      {
        Sid      = "StopOurDatabase" # stop only, never delete; only strata-db
        Effect   = "Allow"
        Action   = ["rds:StopDBInstance"]
        Resource = "arn:aws:rds:ap-south-1:${local.account}:db:${local.db_id}"
      },
    ]
  })
}
