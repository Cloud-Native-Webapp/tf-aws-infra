// Launch Template for Auto Scaling Group
resource "aws_launch_template" "csye6225_asg" {
  name          = "csye6225_asg"
  image_id      = var.ami_id != null && var.ami_id != "" ? var.ami_id : data.aws_ami.custom.id
  instance_type = var.instance_type
  key_name      = var.key_name

  network_interfaces {
    associate_public_ip_address = true
    security_groups             = [aws_security_group.application.id]
  }

  iam_instance_profile {
    name = aws_iam_instance_profile.ec2_profile.name
  }

  block_device_mappings {
    device_name = "/dev/sda1"

    ebs {
      volume_size           = var.root_volume_size
      volume_type           = var.root_volume_type
      delete_on_termination = true
      encrypted             = true
      kms_key_id            = aws_kms_key.ec2.arn
    }
  }

  user_data = base64encode(<<-EOF
#!/bin/bash
set -e
set -x
exec > >(tee /var/log/user-data.log)
exec 2>&1
echo "Starting user data script..."
echo "Fetching database credentials from Secrets Manager..."
SECRET_JSON=$(aws secretsmanager get-secret-value \
  --secret-id ${aws_secretsmanager_secret.db_password.name} \
  --region ${var.aws_region} \
  --query SecretString \
  --output text)
if [ -z "$SECRET_JSON" ]; then
  echo "ERROR: Failed to retrieve secret from Secrets Manager"
  exit 1
fi
DB_PASSWORD=$(echo $SECRET_JSON | jq -r '.password')
if [ -z "$DB_PASSWORD" ] || [ "$DB_PASSWORD" = "null" ]; then
  echo "ERROR: Failed to parse password from secret"
  exit 1
fi
echo "Successfully retrieved database credentials"
echo "Creating app.env file..."
cat > /opt/csye6225/app.env <<ENVFILE
DB_HOST=${aws_db_instance.csye6225.address}
DB_PORT=${aws_db_instance.csye6225.port}
DB_NAME=${var.db_name}
DB_USER=${var.db_user}
DB_PASSWORD="$DB_PASSWORD"
AWS_REGION=${var.aws_region}
S3_BUCKET_NAME=${aws_s3_bucket.webapp.id}
SNS_TOPIC_ARN=${aws_sns_topic.user_verification.arn}
ENVFILE
if [ ! -f /opt/csye6225/app.env ]; then
  echo "ERROR: Failed to create app.env file"
  exit 1
fi
chown csye6225:csye6225 /opt/csye6225/app.env
chmod 600 /opt/csye6225/app.env
echo "app.env file created successfully"
echo "Starting CloudWatch Agent..."
if [ ! -f /opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl ]; then
  echo "ERROR: CloudWatch Agent not installed"
  exit 1
fi
sudo /opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl \
  -a fetch-config \
  -m ec2 \
  -s \
  -c file:/opt/aws/amazon-cloudwatch-agent/etc/cloudwatch-config.json
echo "CloudWatch Agent started successfully"
echo "Restarting webapp service..."
systemctl restart webapp.service
sleep 5
if systemctl is-active --quiet webapp.service; then
  echo "webapp.service is running successfully"
else
  echo "ERROR: webapp.service failed to start"
  systemctl status webapp.service
  exit 1
fi
echo "User data script completed successfully"
EOF
  )

  tag_specifications {
    resource_type = "instance"
    tags = {
      Name = "${var.vpc_name}-asg-instance"
    }
  }

  depends_on = [
    aws_db_instance.csye6225,
    aws_s3_bucket.webapp,
    aws_secretsmanager_secret_version.db_password,
    aws_sns_topic.user_verification,
    aws_kms_key.ec2
  ]
}

// Auto Scaling Group
resource "aws_autoscaling_group" "webapp" {
  name                      = "csye6225-asg"
  min_size                  = 3
  max_size                  = 5
  desired_capacity          = 3
  default_cooldown          = 60
  vpc_zone_identifier       = aws_subnet.public[*].id
  target_group_arns         = [aws_lb_target_group.webapp.arn]
  wait_for_capacity_timeout = "10m" # Wait for instances to launch and become healthy
  health_check_type         = "ELB"
  health_check_grace_period = 300

  launch_template {
    id      = aws_launch_template.csye6225_asg.id
    version = "$Latest"
  }

  tag {
    key                 = "Name"
    value               = "${var.vpc_name}-asg-instance"
    propagate_at_launch = true
  }

  tag {
    key                 = "Environment"
    value               = var.vpc_name
    propagate_at_launch = true
  }
}

// Scale Up Policy
resource "aws_autoscaling_policy" "scale_up" {
  name                   = "csye6225-scale-up-policy"
  scaling_adjustment     = 1
  adjustment_type        = "ChangeInCapacity"
  cooldown               = 60
  autoscaling_group_name = aws_autoscaling_group.webapp.name
}

// Scale Down Policy
resource "aws_autoscaling_policy" "scale_down" {
  name                   = "csye6225-scale-down-policy"
  scaling_adjustment     = -1
  adjustment_type        = "ChangeInCapacity"
  cooldown               = 60
  autoscaling_group_name = aws_autoscaling_group.webapp.name
}

// CloudWatch Alarm for Scale Up (CPU > 5%)
resource "aws_cloudwatch_metric_alarm" "cpu_high" {
  alarm_name          = "csye6225-cpu-high"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  metric_name         = "CPUUtilization"
  namespace           = "AWS/EC2"
  period              = 60
  statistic           = "Average"
  threshold           = 5

  dimensions = {
    AutoScalingGroupName = aws_autoscaling_group.webapp.name
  }

  alarm_description = "This metric monitors high CPU utilization"
  alarm_actions     = [aws_autoscaling_policy.scale_up.arn]
}

// CloudWatch Alarm for Scale Down (CPU < 3%)
resource "aws_cloudwatch_metric_alarm" "cpu_low" {
  alarm_name          = "csye6225-cpu-low"
  comparison_operator = "LessThanThreshold"
  evaluation_periods  = 1
  metric_name         = "CPUUtilization"
  namespace           = "AWS/EC2"
  period              = 60
  statistic           = "Average"
  threshold           = 3

  dimensions = {
    AutoScalingGroupName = aws_autoscaling_group.webapp.name
  }

  alarm_description = "This metric monitors low CPU utilization"
  alarm_actions     = [aws_autoscaling_policy.scale_down.arn]
}
