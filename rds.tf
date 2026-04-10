# Random DB Password
resource "random_password" "db_password" {
  length           = 16
  special          = true
  override_special = "!#$%&*()-_=+[]{}<>:?"
}

# DB Security Group
resource "aws_security_group" "database" {
  name        = "database"
  description = "Security group for RDS database"
  vpc_id      = aws_vpc.main.id

  ingress {
    from_port       = 3306
    to_port         = 3306
    protocol        = "tcp"
    security_groups = [aws_security_group.application.id]
    description     = "MySQL from application security group"
  }

  tags = {
    Name = "database-sg"
  }
}

# DB Parameter Group
resource "aws_db_parameter_group" "custom" {
  name   = "csye6225-db-params"
  family = "mysql8.0"

  tags = {
    Name = "csye6225-db-parameter-group"
  }
}

# DB Subnet Group
resource "aws_db_subnet_group" "private" {
  name       = "csye6225-db-subnet-group"
  subnet_ids = aws_subnet.private[*].id

  tags = {
    Name = "csye6225-db-subnet-group"
  }
}

# RDS Instance
resource "aws_db_instance" "csye6225" {
  identifier        = "csye6225"
  engine            = "mysql"
  engine_version    = "8.0"
  instance_class    = "db.t3.micro"
  allocated_storage = 20
  storage_type      = "gp2"
  storage_encrypted = true
  kms_key_id        = aws_kms_key.rds.arn

  db_name  = var.db_name
  username = var.db_user
  password = random_password.db_password.result

  db_subnet_group_name   = aws_db_subnet_group.private.name
  parameter_group_name   = aws_db_parameter_group.custom.name
  vpc_security_group_ids = [aws_security_group.database.id]

  publicly_accessible = false
  skip_final_snapshot = true
  multi_az            = false

  tags = {
    Name = "csye6225-rds-instance"
  }
}