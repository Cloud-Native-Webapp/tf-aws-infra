# DynamoDB Table for Email Tracking (prevent duplicates)
resource "aws_dynamodb_table" "email_tracking" {
  name         = "email-tracking"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "email"

  attribute {
    name = "email"
    type = "S"
  }

  ttl {
    attribute_name = "ttl"
    enabled        = true
  }

  tags = {
    Name = "email-tracking"
  }
}

# IAM Role for Lambda Function
resource "aws_iam_role" "lambda_exec" {
  name = "lambda-email-verification-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "lambda.amazonaws.com"
        }
      }
    ]
  })

  tags = {
    Name = "lambda-exec-role"
  }
}

# Lambda Basic Execution Policy (CloudWatch Logs)
resource "aws_iam_role_policy_attachment" "lambda_basic" {
  role       = aws_iam_role.lambda_exec.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

# IAM Policy for DynamoDB Access
resource "aws_iam_role_policy" "lambda_dynamodb" {
  name = "lambda-dynamodb-policy"
  role = aws_iam_role.lambda_exec.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "dynamodb:PutItem",
          "dynamodb:GetItem",
          "dynamodb:UpdateItem",
          "dynamodb:Query"
        ]
        Resource = aws_dynamodb_table.email_tracking.arn
      }
    ]
  })
}

# IAM Policy for Secrets Manager (SendGrid API Key)
resource "aws_iam_role_policy" "lambda_secrets" {
  name = "lambda-secrets-policy"
  role = aws_iam_role.lambda_exec.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "secretsmanager:GetSecretValue",
          "secretsmanager:DescribeSecret"
        ]
        Resource = aws_secretsmanager_secret.sendgrid_api_key.arn
      }
    ]
  })
}

# Secrets Manager Secret for SendGrid API Key
resource "aws_secretsmanager_secret" "sendgrid_api_key" {
  name                    = var.sendgrid_secret_name
  description             = "SendGrid API Key for email verification Lambda function"
  kms_key_id              = aws_kms_key.secrets.arn
  recovery_window_in_days = 7

  tags = {
    Name = var.sendgrid_secret_name
  }
}

# Secrets Manager Secret Version for SendGrid API Key
resource "aws_secretsmanager_secret_version" "sendgrid_api_key" {
  secret_id = aws_secretsmanager_secret.sendgrid_api_key.id
  secret_string = jsonencode({
    api_key = var.sendgrid_api_key
  })
}

# SNS Topic Subscription for Lambda
resource "aws_sns_topic_subscription" "lambda_subscription" {
  topic_arn = aws_sns_topic.user_verification.arn
  protocol  = "lambda"
  endpoint  = "arn:aws:lambda:${var.aws_region}:${data.aws_caller_identity.current.account_id}:function:email-verification-lambda"
}

# Data source to get current AWS account ID
data "aws_caller_identity" "current" {}

# Lambda permission to allow SNS to invoke the function
resource "aws_lambda_permission" "sns_invoke" {
  statement_id  = "AllowSNSInvoke"
  action        = "lambda:InvokeFunction"
  function_name = "email-verification-lambda"
  principal     = "sns.amazonaws.com"
  source_arn    = aws_sns_topic.user_verification.arn
}
