# RDS Outputs
output "rds_endpoint" {
  description = "RDS instance endpoint"
  value       = aws_db_instance.csye6225.endpoint
}

output "rds_address" {
  description = "RDS instance address"
  value       = aws_db_instance.csye6225.address
}

# S3 Outputs
output "s3_bucket_name" {
  description = "S3 bucket name for webapp"
  value       = aws_s3_bucket.webapp.id
}

# Load Balancer Outputs
output "load_balancer_dns" {
  description = "Load balancer DNS name"
  value       = aws_lb.webapp.dns_name
}

# Secrets Manager Outputs
output "db_secret_arn" {
  description = "ARN of the database password secret in Secrets Manager"
  value       = aws_secretsmanager_secret.db_password.arn
  sensitive   = true
}

output "db_secret_name" {
  description = "Name of the database password secret in Secrets Manager"
  value       = aws_secretsmanager_secret.db_password.name
}

# SNS Outputs
output "sns_topic_arn" {
  description = "ARN of the SNS topic for user email verification"
  value       = aws_sns_topic.user_verification.arn
}

# Lambda Outputs
output "lambda_role_arn" {
  description = "ARN of the Lambda execution role"
  value       = aws_iam_role.lambda_exec.arn
}

output "dynamodb_table_name" {
  description = "Name of the DynamoDB table for email tracking"
  value       = aws_dynamodb_table.email_tracking.name
}

output "sendgrid_secret_name" {
  description = "Name of the SendGrid API key secret in Secrets Manager"
  value       = aws_secretsmanager_secret.sendgrid_api_key.name
}

# KMS Outputs
output "ec2_kms_key_id" {
  description = "KMS key ID for EC2 EBS encryption (for Packer)"
  value       = aws_kms_key.ec2.key_id
}
