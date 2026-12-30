# ipt-service-server: Jenkins (and the Docker Compose copy of STRATA). Taken over, never rebuilt:
# a new server would mean installing Jenkins and its jobs again.

# Role the server uses instead of AWS keys. Jenkins gets short-lived access from it.
resource "aws_iam_role" "jenkins" {
  name        = "jenkins-ecr-role"
  description = "Allows EC2 instances to call AWS services on your behalf." # as in AWS
  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Principal = { Service = "ec2.amazonaws.com" }, Action = "sts:AssumeRole" }]
  })
  lifecycle { prevent_destroy = true }
}

resource "aws_iam_instance_profile" "jenkins" {
  name = "jenkins-ecr-role"
  role = aws_iam_role.jenkins.name
}

data "aws_caller_identity" "me" {}

locals {
  account = data.aws_caller_identity.me.account_id
  repos   = ["product", "user", "gateway", "order"]
}

# What Jenkins may do in AWS: push only to the four STRATA repositories, and find the cluster. Nothing else.
resource "aws_iam_role_policy" "jenkins_ci" {
  name = "strata-ci"
  role = aws_iam_role.jenkins.name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Sid = "EcrLogin", Effect = "Allow", Action = ["ecr:GetAuthorizationToken"], Resource = "*" }, # this action has no resource
      {
        Sid    = "PushPullStrataOnly"
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability", "ecr:InitiateLayerUpload", "ecr:UploadLayerPart",
          "ecr:CompleteLayerUpload", "ecr:PutImage", "ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer",
          "ecr:DescribeImages", "ecr:DescribeImageScanFindings"
        ]
        Resource = [for r in local.repos : "arn:aws:ecr:ap-south-1:${local.account}:repository/strata/${r}"]
      },
      {
        Sid      = "FindCluster" # needed by "aws eks update-kubeconfig"
        Effect   = "Allow"
        Action   = ["eks:DescribeCluster"]
        Resource = "arn:aws:eks:ap-south-1:${local.account}:cluster/strata-eks"
      }
    ]
  })
}

# Only used when building from nothing: the latest Ubuntu 24.04 image from Canonical.
data "aws_ami" "ubuntu" {
  count       = var.server.ami == "" ? 1 : 0
  most_recent = true
  owners      = ["099720109477"] # Canonical
  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }
}

resource "aws_instance" "jenkins" {
  ami                    = var.server.ami != "" ? var.server.ami : data.aws_ami.ubuntu[0].id
  instance_type          = var.server.instance_type
  subnet_id              = aws_subnet.all["vijay-public-1a"].id
  vpc_security_group_ids = [aws_security_group.app.id]
  iam_instance_profile   = aws_iam_instance_profile.jenkins.name
  key_name               = var.server.key_name

  root_block_device {
    volume_type = "gp3"
    volume_size = var.server.disk_gb # Docker images, Jenkins workspaces and the Trivy database fill disk fast
  }

  metadata_options {
    http_tokens                 = "required" # IMDSv2 only: protects the role's keys from a common web attack (SSRF)
    http_put_response_hop_limit = 2          # 2, so Jenkins inside a Docker container can still use the role
  }

  tags = { Name = "ipt-service-server" }

  lifecycle {
    prevent_destroy = true
    # These can't change without a NEW server. Ignored, so a newer Ubuntu image or key never replaces Jenkins.
    ignore_changes = [ami, key_name, user_data, associate_public_ip_address]
  }
}
