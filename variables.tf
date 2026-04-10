variable "aws_region" {
  description = "AWS region to deploy resources"
  type        = string
}

variable "aws_profile" {
  description = "AWS CLI profile to use"
  type        = string
  default     = null
}

variable "dev_account_ID" {
  description = "AWS Dev Account ID"
  type        = string
  default     = null
}

variable "key_name" {
  description = "SSH key pair name"
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR block for VPC"
  type        = string
}

variable "vpc_name" {
  description = "Name tag for the VPC"
  type        = string
}

variable "public_subnet_cidrs" {
  description = "CIDR blocks for public subnets"
  type        = list(string)
}

variable "private_subnet_cidrs" {
  description = "CIDR blocks for private subnets"
  type        = list(string)
}

variable "subnet_count" {
  description = "Number of subnets to create in each category (public/private)"
  type        = number
}

variable "instance_type" {
  description = "EC2 instance type"
  type        = string
  default     = "t2.micro"
}

variable "db_name" {
  description = "Database name"
  type        = string
  sensitive   = true
}

variable "db_user" {
  description = "Database username"
  type        = string
  sensitive   = true
}

# No longer needed - password is auto-generated using random_password resource
# variable "db_password" {
#   description = "Database password"
#   type        = string
#   sensitive   = true
# }

variable "root_volume_size" {
  description = "Root volume size in GB"
  type        = number
  default     = 25
}

variable "root_volume_type" {
  description = "Root volume type"
  type        = string
  default     = "gp2"
}

variable "domain_name" {
  description = "Domain name for the application"
  type        = string
}

variable "ami_id" {
  description = "Custom AMI ID to use for EC2 instance. If not provided, the most recent AMI matching the filter will be used"
  type        = string
  default     = null
}

variable "ssl_certificate_arn" {
  description = "ARN of the SSL certificate in ACM (for dev) or imported certificate (for demo)"
  type        = string
}

variable "sendgrid_api_key" {
  description = "SendGrid API key for sending verification emails"
  type        = string
  sensitive   = true
}

variable "sendgrid_secret_name" {
  description = "Name of the SendGrid API key secret in AWS Secrets Manager"
  type        = string
  default     = "sendgrid-api-key"
}