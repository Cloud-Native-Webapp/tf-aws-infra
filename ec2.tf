data "aws_ami" "custom" {
  most_recent = true
  owners      = ["self", var.dev_account_ID]

  filter {
    name   = "name"
    values = ["csye6225-app-*"]
  }

  filter {
    name   = "state"
    values = ["available"]
  }
}

# Standalone EC2 instance - COMMENTED OUT as we're using Auto Scaling Group
# This resource is kept for reference but not deployed
# resource "aws_instance" "app" {
#   ami                    = var.ami_id != null && var.ami_id != "" ? var.ami_id : data.aws_ami.custom.id
#   instance_type          = var.instance_type
#   key_name               = var.key_name
#   subnet_id              = aws_subnet.public[0].id
#   vpc_security_group_ids = [aws_security_group.application.id]
#   iam_instance_profile   = aws_iam_instance_profile.ec2_profile.name
#
#   disable_api_termination = false
#
#   root_block_device {
#     volume_size           = var.root_volume_size
#     volume_type           = var.root_volume_type
#     delete_on_termination = true
#   }
#
#   user_data = <<-EOF
#     #!/bin/bash
#     cat > /opt/csye6225/app.env <<ENVFILE
#     DB_HOST=${aws_db_instance.csye6225.address}
#     DB_PORT=${aws_db_instance.csye6225.port}
#     DB_NAME=${var.db_name}
#     DB_USER=${var.db_user}
#     DB_PASSWORD=${random_password.db_password.result}
#     AWS_REGION=${var.aws_region}
#     S3_BUCKET_NAME=${aws_s3_bucket.webapp.id}
#     ENVFILE
#     chown csye6225:csye6225 /opt/csye6225/app.env
#     chmod 600 /opt/csye6225/app.env
#     echo "Starting CloudWatch Agent..."
#     sudo /opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl \
#         -a fetch-config \
#         -m ec2 \
#         -s \
#         -c file:/opt/aws/amazon-cloudwatch-agent/etc/cloudwatch-config.json
#
#     echo "CloudWatch Agent started successfully"
#     systemctl restart webapp.service
#     echo "User data script completed successfully"
#     EOF
#
#   depends_on = [
#     aws_db_instance.csye6225,
#     aws_s3_bucket.webapp
#   ]
#
#   tags = {
#     Name = "${var.vpc_name}-app-instance"
#   }
# }