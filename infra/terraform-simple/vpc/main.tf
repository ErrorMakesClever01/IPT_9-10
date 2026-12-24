# Network for the cluster: 2 public subnets in 2 zones, no NAT gateway (free)
resource "aws_vpc" "main" {
  cidr_block           = "10.2.0.0/16" # 10.2 so it doesn't clash with vijay-vpc (10.1)
  enable_dns_hostnames = true
  tags                 = { Name = "strata-simple-vpc" }
}

resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id
  tags   = { Name = "strata-simple-igw" }
}

resource "aws_subnet" "public" {
  count                   = 2
  vpc_id                  = aws_vpc.main.id
  cidr_block              = cidrsubnet("10.2.0.0/16", 8, count.index + 1) # 10.2.1.0/24, 10.2.2.0/24
  availability_zone       = ["ap-south-1a", "ap-south-1b"][count.index]
  map_public_ip_on_launch = true # nodes get a public IP, so they can pull images without NAT
  tags                    = { Name = "strata-simple-public-${count.index + 1}" }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }
  tags = { Name = "strata-simple-public-rt" }
}

resource "aws_route_table_association" "public" {
  count          = 2
  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

output "vpc_id" {
  value = aws_vpc.main.id
}

output "subnet_ids" {
  value = aws_subnet.public[*].id
}
