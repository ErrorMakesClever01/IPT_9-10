# strata-db: PostgreSQL 16 with all service data. The most important thing here, so it has three locks:
# prevent_destroy (Terraform refuses), deletion_protection (AWS refuses), and a final snapshot if it is ever deleted.

resource "aws_db_subnet_group" "main" {
  name        = "vijay-db-subnets"
  description = "vijay-db-subnets"       # as in AWS
  subnet_ids  = local.private_subnet_ids # two zones are required by RDS, even for one instance
  tags        = { Name = "vijay-db-subnets" }
}

resource "aws_db_instance" "main" {
  identifier     = "strata-db"
  engine         = "postgres"
  engine_version = "16" # major version only: AWS applies minor updates without a Terraform change
  instance_class = "db.t4g.micro"
  db_name        = "strata_db"
  username       = var.db_admin_username

  # Password: never in code. New database -> RDS creates it and keeps it in Secrets Manager.
  # Existing database -> its current password stays as it is (ignore_changes below).
  manage_master_user_password = true

  allocated_storage      = 20
  storage_encrypted      = true # already on in AWS. Must stay in the code: without this line Terraform would rebuild the database
  max_allocated_storage  = 1000 # as in AWS: the disk may grow by itself when it is nearly full (GB limit)
  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [aws_security_group.db.id]
  multi_az               = false # one zone keeps it in the free tier; companies use true for production

  # Same as in AWS today, written down so nobody changes them by accident
  backup_retention_period               = 1    # daily backup, kept 1 day (companies keep 7 to 35 days)
  performance_insights_enabled          = true # shows which queries are slow
  performance_insights_retention_period = 7    # days; 7 is the free amount

  publicly_accessible = false # INTENDED CHANGE: only reachable from inside the VPC
  apply_immediately   = true  # make that change now, not at the next maintenance window

  deletion_protection       = true
  skip_final_snapshot       = false
  final_snapshot_identifier = "strata-db-final"
  copy_tags_to_snapshot     = true

  lifecycle {
    prevent_destroy = true
    ignore_changes = [
      manage_master_user_password, password, # don't rotate the password of the existing database
      engine_version                         # AWS installs minor updates itself (now 16.16); Terraform must not try to go back
    ]
  }
}
