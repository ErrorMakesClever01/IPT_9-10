# modules/rds/main.tf
# One PostgreSQL 16 instance with database strata_db, shared by user/product/order.
# Each service still gets its own login + schema (user_svc, product_svc, order_svc), created by SQL
# after the DB is up (see k8s/README.md). Terraform only creates the server.

resource "aws_db_subnet_group" "this" {
  name       = "${var.name}-db-subnets"
  subnet_ids = var.db_subnet_ids # the private DB subnets, no internet route
}

# Firewall: only the EKS nodes may talk to Postgres on 5432
resource "aws_security_group" "db" {
  name        = "${var.name}-db-sg"
  description = "PostgreSQL from EKS nodes only"
  vpc_id      = var.vpc_id

  ingress {
    description     = "Postgres from EKS nodes"
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = var.allowed_security_group_ids
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_db_instance" "this" {
  identifier     = "${var.name}-postgres"
  engine         = "postgres"
  engine_version = var.engine_version
  instance_class = var.instance_class

  allocated_storage = var.allocated_storage
  storage_type      = "gp3"
  storage_encrypted = true

  db_name  = var.db_name  # strata_db
  username = var.username # admin login (like the "postgres" superuser locally)

  # RDS generates the admin password and keeps it in Secrets Manager.
  # Nothing secret ends up in .tf files or tfvars.
  manage_master_user_password = true

  db_subnet_group_name   = aws_db_subnet_group.this.name
  vpc_security_group_ids = [aws_security_group.db.id]
  publicly_accessible    = false
  multi_az               = var.multi_az # true = standby in 2nd AZ, doubles the cost

  backup_retention_period = var.backup_retention_days
  skip_final_snapshot     = var.skip_final_snapshot # true in dev so destroy is quick
  deletion_protection     = var.deletion_protection
}
