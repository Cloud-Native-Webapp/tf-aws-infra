# Secrets Manager Secret for RDS Database Password
resource "aws_secretsmanager_secret" "db_password" {
  name                    = "rds-db-password-${random_uuid.secret_suffix.result}"
  description             = "Database password for RDS MySQL instance"
  kms_key_id              = aws_kms_key.secrets.arn
  recovery_window_in_days = 7

  tags = {
    Name = "rds-db-password"
  }
}

# Random UUID for secret name uniqueness
resource "random_uuid" "secret_suffix" {}

# Store the database password in Secrets Manager
resource "aws_secretsmanager_secret_version" "db_password" {
  secret_id = aws_secretsmanager_secret.db_password.id
  secret_string = jsonencode({
    username = var.db_user
    password = random_password.db_password.result
    engine   = "mysql"
    host     = aws_db_instance.csye6225.address
    port     = aws_db_instance.csye6225.port
    dbname   = var.db_name
  })
}
