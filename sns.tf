# SNS Topic for User Email Verification
resource "aws_sns_topic" "user_verification" {
  name              = "user-email-verification"
  display_name      = "User Email Verification Topic"
  kms_master_key_id = aws_kms_key.secrets.arn

  tags = {
    Name = "user-email-verification"
  }
}

# SNS Topic Subscription (will be created by Lambda function)

