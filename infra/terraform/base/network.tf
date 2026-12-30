# The network every other layer uses. Outputs (outputs.tf) give the IDs to them, so nothing is looked up by name.

resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true # RDS and EKS need DNS names inside the VPC
  tags                 = { Name = "vijay-vpc" }
}

resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id
  tags   = { Name = "vijay-igw" }
}

resource "aws_subnet" "all" {
  for_each                = var.subnets
  vpc_id                  = aws_vpc.main.id
  cidr_block              = each.value.cidr
  availability_zone       = each.value.az
  map_public_ip_on_launch = each.value.public # public subnets: servers and EKS nodes get a public IP (no NAT gateway to pay for)

  # Public subnets carry the tag the AWS Load Balancer Controller looks for, so it may put the ALB there.
  # Kept here permanently (free), so the cluster layer no longer changes the network.
  tags = merge(
    { Name = each.key },
    each.value.public ? { "kubernetes.io/role/elb" = "1" } : {}
  )
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }
  tags = { Name = "vijay-public-rt" }
}

resource "aws_route_table_association" "public" {
  for_each       = { for k, s in var.subnets : k => s if s.public }
  subnet_id      = aws_subnet.all[each.key].id
  route_table_id = aws_route_table.public.id
}
# Private subnets keep the VPC's main route table (local traffic only): the database has no way to the internet.

locals {
  public_subnet_ids  = [for k, s in var.subnets : aws_subnet.all[k].id if s.public]
  private_subnet_ids = [for k, s in var.subnets : aws_subnet.all[k].id if !s.public]
  public_cidrs       = [for k, s in var.subnets : s.cidr if s.public]
}

# Firewall of the Jenkins server. Rules are written inside the group, so Terraform keeps them EXACTLY as listed:
# a rule someone adds by hand in the console shows up in the next plan as a change.
resource "aws_security_group" "app" {
  name        = "vijay-app-sg"
  description = var.app_sg_description
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "SSH from my IP only"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.admin_cidr]
  }
  ingress {
    description = "Jenkins from my IP only"
    from_port   = 8080
    to_port     = 8080
    protocol    = "tcp"
    cidr_blocks = [var.admin_cidr]
  }
  ingress {
    description = "STRATA on Docker Compose from my IP only"
    from_port   = 8088
    to_port     = 8088
    protocol    = "tcp"
    cidr_blocks = [var.admin_cidr]
  }
  egress {
    description = "All outbound (updates, ECR, GitHub)"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
  tags = { Name = "vijay-app-sg" }
}

# Firewall of the database: only PostgreSQL (5432), only from inside.
# INTENDED CHANGE: the old SSH rule (22) is not listed, so the plan removes it. Nobody logs in to RDS with SSH.
resource "aws_security_group" "db" {
  name        = "vijay-db-sg"
  description = var.db_sg_description
  vpc_id      = aws_vpc.main.id

  ingress {
    description     = "Postgres from the Jenkins and Compose server"
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.app.id]
  }
  ingress {
    # EKS pods get IPs from the public subnets. A range rule here (instead of the cluster's own group) means
    # this rule doesn't change when the cluster is destroyed and created again every day.
    description = "Postgres from EKS pods and nodes in the public subnets"
    from_port   = 5432
    to_port     = 5432
    protocol    = "tcp"
    cidr_blocks = local.public_cidrs
  }
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
  tags = { Name = "vijay-db-sg" }
}
