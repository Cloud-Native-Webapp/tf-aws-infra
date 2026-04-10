# tf-aws-infra-02

## Overview
Complete Terraform Infrastructure as Code (IaC) for deploying a full-stack web application on AWS. This project provisions a production-ready three-tier architecture including networking, compute, database, storage, DNS, IAM permissions, and monitoring infrastructure.

## Project Purpose
CSYE 6225 (Network Structures and Cloud Computing) course assignment demonstrating cloud infrastructure automation using Terraform to deploy a web application with:
- Multi-AZ VPC networking
- Application server with custom AMI
- Managed MySQL database
- Object storage with S3
- DNS configuration with Route53
- CloudWatch monitoring and logging
- Secure IAM role-based permissions

## Architecture

### High-Level Overview
```
                    ┌─────────────┐
                    │   Client    │
                    └──────┬──────┘
                           │
                    ┌──────▼──────┐
                    │  Route53    │
                    │  (DNS A     │
                    │   Record)   │
                    └──────┬──────┘
                           │
┌──────────────────────────▼───────────────────────────────────┐
│                          VPC                                 │
│                                                              │
│  ┌───────────────────────────────────────────────────────┐  │
│  │              Application Load Balancer                │  │
│  │                   (Port 80 → 8080)                    │  │
│  └───────────────────────────┬───────────────────────────┘  │
│                              │                               │
│  ┌───────────────────────────▼───────────────────────────┐  │
│  │          Auto Scaling Group (3-5 instances)           │  │
│  │  ┌─────────┐    ┌─────────┐    ┌─────────┐           │  │
│  │  │  EC2-1  │    │  EC2-2  │    │  EC2-3  │           │  │
│  │  │  :8080  │    │  :8080  │    │  :8080  │           │  │
│  │  └────┬────┘    └────┬────┘    └────┬────┘           │  │
│  └───────┼──────────────┼──────────────┼────────────────┘  │
│          │              │              │                    │
│          │              │              │                    │
│  ┌───────┴──────────────┴──────────────┴───────────────┐   │
│  │                Private Subnets (3 AZs)              │   │
│  │                  ┌──────────┐                       │   │
│  │                  │   RDS    │                       │   │
│  │                  │  MySQL   │                       │   │
│  │                  └──────────┘                       │   │
│  └──────────────────────────────────────────────────────┘  │
│                                                             │
│  ┌──────────────────────────────────────────────────────┐  │
│  │              Internet Gateway                        │  │
│  └──────────────────────────────────────────────────────┘  │
└─────────────────────────────────────────────────────────────┘
                           │
                    ┌──────▼──────┐
                    │     S3      │
                    │   Bucket    │
                    └─────────────┘
```

### AWS Resources Created

#### 1. Networking Layer (main.tf)
- **VPC**: Single Virtual Private Cloud with DNS support and hostnames enabled
- **Public Subnets**: 3 subnets across different availability zones
  - Auto-assign public IP enabled
  - Used for: EC2 application server
  - CIDR: Configurable via `public_subnet_cidrs`
- **Private Subnets**: 3 subnets across different availability zones
  - No public IP assignment
  - Used for: RDS database instances
  - CIDR: Configurable via `private_subnet_cidrs`
- **Internet Gateway**: Provides internet access for public subnets
- **Route Tables**:
  - Public route table with 0.0.0.0/0 → Internet Gateway
  - Private route table (isolated, no internet access)
- **Route Table Associations**: Links each subnet to appropriate route table

#### 2. Compute Layer (autoscaling.tf)
- **Launch Template** (`csye6225_asg`):
  - AMI: Custom application image (csye6225-app-*) from dev account
  - Instance Type: Configurable (default: t2.micro)
  - Root Volume: Configurable size and type (default: 25GB gp2)
  - IAM Instance Profile: Attached for S3 and CloudWatch access
  - Network: Public IP auto-assigned, application security group attached
  - User Data Script:
    - Creates `/opt/csye6225/app.env` with database credentials
    - Configures AWS region and S3 bucket environment variables
    - Starts CloudWatch Agent for monitoring
    - Restarts webapp service
  - Dependencies: Waits for RDS instance and S3 bucket creation

- **Auto Scaling Group**:
  - Name: `csye6225-asg`
  - Minimum Size: 3 instances
  - Maximum Size: 5 instances
  - Desired Capacity: 1 instance
  - Cooldown Period: 60 seconds
  - Deployment: Spans all 3 public subnets across availability zones
  - Target Group: Registered with Application Load Balancer
  - Tags: Environment and Name tags propagated to all instances

- **Auto Scaling Policies**:
  - **Scale Up Policy**: Triggered when average CPU utilization > 5%
    - Action: Add 1 instance
    - Cooldown: 60 seconds
  - **Scale Down Policy**: Triggered when average CPU utilization < 3%
    - Action: Remove 1 instance
    - Cooldown: 60 seconds
  - **CloudWatch Alarms**: Monitor ASG CPU metrics and trigger scaling actions

#### 3. Database Layer (rds.tf)
- **Random Password Generator**:
  - 16-character auto-generated password
  - Includes special characters
  - Eliminates need for manual secret management
- **RDS MySQL Instance**:
  - Engine: MySQL 8.0
  - Instance Class: db.t3.micro
  - Storage: 20GB GP2 SSD
  - Encryption: Storage encrypted at rest
  - Multi-AZ: Disabled (development configuration)
  - Public Access: Disabled (private subnet only)
  - Backup: 7-day retention window
  - Skip Final Snapshot: Enabled (development)
- **DB Subnet Group**: Spans all 3 private subnets for availability
- **DB Parameter Group**: Custom MySQL 8.0 parameter group
- **DB Security Group**: Restricts MySQL (port 3306) to application security group only

#### 4. Security Layer (security_groups.tf)
- **Load Balancer Security Group**:
  - Name: `load_balancer`
  - Ingress Rules:
    - HTTP (80/tcp) from 0.0.0.0/0 - Public web traffic
    - HTTPS (443/tcp) from 0.0.0.0/0 - Secure web traffic
  - Egress Rules: Allow all outbound traffic
  - Purpose: Controls access to Application Load Balancer

- **Application Security Group**:
  - Name: `application`
  - Ingress Rules:
    - SSH (22/tcp) from 0.0.0.0/0 - Management access
    - Application (8080/tcp) from Load Balancer Security Group ONLY
  - Egress Rules: Allow all outbound traffic
  - Purpose: Restricts direct internet access to application instances
  - Note: Application port only accessible via load balancer, not directly from internet

#### 5. Storage Layer (s3.tf)
- **S3 Bucket**:
  - Naming: Random UUID suffix for global uniqueness
  - Encryption: AES256 server-side encryption enforced
  - Public Access: Completely blocked (all 4 settings disabled)
  - Lifecycle Policy: Transition to Standard-IA after 30 days
  - Force Destroy: Enabled for easy cleanup
  - Use Case: Application file storage (uploads, assets, etc.)

#### 6. Load Balancing Layer (loadbalancer.tf)
- **Application Load Balancer**:
  - Name: `csye6225-lb`
  - Type: Application Load Balancer (Layer 7)
  - Scheme: Internet-facing
  - Subnets: Spans all 3 public subnets for high availability
  - Security Group: Load balancer security group attached
  - Deletion Protection: Disabled (for development)

- **Target Group**:
  - Name: `csye6225-lb-tg`
  - Protocol: HTTP
  - Port: 8080 (application port)
  - Health Check:
    - Path: `/healthz`
    - Protocol: HTTP
    - Interval: 30 seconds
    - Timeout: 5 seconds
    - Healthy Threshold: 2 consecutive successes
    - Unhealthy Threshold: 2 consecutive failures
    - Matcher: HTTP 200 status code

- **Listener**:
  - Protocol: HTTP
  - Port: 80
  - Default Action: Forward traffic to target group
  - Routes all incoming HTTP traffic to application instances on port 8080

#### 7. IAM Layer (iam.tf)
- **EC2 IAM Role**: `EC2-CSYE6225`
  - Trust Policy: Allows EC2 service to assume role
- **Inline S3 Policy**: `WebAppS3`
  - Permissions: PutObject, GetObject, DeleteObject
  - Scope: Specific to webapp S3 bucket only
- **CloudWatch Policies**:
  - AWS Managed: `CloudWatchAgentServerPolicy`
  - Custom Policy: Additional permissions for logs and metrics
- **IAM Instance Profile**: Links role to EC2 instance

#### 8. DNS Layer (route53.tf)
- **Route53 Hosted Zone** (Data Source):
  - Queries existing hosted zone for domain name
  - Supports subdomain delegation (e.g., dev.example.com, demo.example.com)
  - Must be created manually in AWS Console prior to Terraform deployment

- **Route53 A Record** (Alias):
  - Type: A record (IPv4 address)
  - Name: Domain name from variable (e.g., dev.example.com)
  - Target: Application Load Balancer DNS name
  - Alias Record: Yes (no TTL, managed by AWS)
  - Health Check: Evaluates target health enabled
  - Purpose: Provides static domain endpoint for dynamic auto-scaled instances
  - Application accessible at: `http://dev.yourdomain.tld` or `http://demo.yourdomain.tld`

## Prerequisites

### Required Software
- **Terraform**: v1.5.0 or later
- **AWS CLI**: Configured with valid credentials
- **Git**: For version control

### AWS Permissions Required
IAM permissions needed to run this Terraform configuration:
- VPC and Networking (VPC, Subnets, IGW, Route Tables)
- EC2 (Instances, Security Groups, AMIs)
- RDS (Instances, Subnet Groups, Parameter Groups)
- S3 (Bucket creation and management)
- IAM (Roles, Policies, Instance Profiles)
- Route53 (Hosted Zones, DNS Records)
- CloudWatch (optional, for monitoring verification)

### AWS Account Setup
Configure AWS CLI with credentials:
```bash
aws configure --profile <your-profile>
```

Required inputs:
- AWS Access Key ID
- AWS Secret Access Key
- Default region (e.g., us-east-1)
- Default output format (e.g., json)

## SSL Certificate Configuration

### For Development Environment
Use AWS Certificate Manager (ACM) to request a free SSL certificate:
1. Go to AWS Certificate Manager in your AWS Console
2. Request a public certificate for your domain
3. Validate the certificate using DNS or email validation
4. Once validated, note the certificate ARN
5. Add the ARN to your `terraform.tfvars` file

### For Demo Environment
Import an SSL certificate from Namecheap or another SSL vendor:

1. **Purchase SSL certificate** from Namecheap, Let's Encrypt, or another vendor
2. **Download certificate files**:
   - Certificate file (e.g., `certificate.crt`)
   - Private key file (e.g., `private.key`)
   - Certificate chain file (e.g., `ca_bundle.crt`)

3. **Import certificate to AWS Certificate Manager using AWS CLI**:
```bash
aws acm import-certificate \
  --certificate fileb://certificate.crt \
  --private-key fileb://private.key \
  --certificate-chain fileb://ca_bundle.crt \
  --region us-east-1 \
  --profile demo
```

4. **Note the certificate ARN** from the output:
```json
{
    "CertificateArn": "arn:aws:acm:us-east-1:123456789012:certificate/12345678-1234-1234-1234-123456789012"
}
```

5. **Add the ARN to your `terraform.tfvars`**:
```hcl
ssl_certificate_arn = "arn:aws:acm:us-east-1:123456789012:certificate/12345678-1234-1234-1234-123456789012"
```

### Certificate Requirements
- The certificate must be valid for your domain (e.g., `demo.example.com`)
- Private key must be RSA 2048-bit or higher
- Certificate must be in PEM format
- The load balancer will use TLS 1.3 and TLS 1.2 (policy: `ELBSecurityPolicy-TLS13-1-2-2021-06`)

### HTTPS Configuration
- **HTTPS Port**: 443
- **HTTP Port**: 80 (optional, HTTP to HTTPS redirection not required)
- **Traffic Flow**: Client → Load Balancer (HTTPS) → EC2 Instances (HTTP on port 8080)
- Users should access the application via HTTPS for secure communication

## Configuration

### Variables

#### Required Variables (No Defaults)
Must be provided in `terraform.tfvars` or via command line:

| Variable | Type | Description | Example |
|----------|------|-------------|---------|
| `aws_region` | string | AWS region for deployment | `us-east-1` |
| `vpc_cidr` | string | CIDR block for VPC | `10.0.0.0/16` |
| `vpc_name` | string | Name prefix for all resources | `my-vpc` |
| `public_subnet_cidrs` | list(string) | CIDR blocks for public subnets | `["10.0.1.0/24", "10.0.2.0/24", "10.0.3.0/24"]` |
| `private_subnet_cidrs` | list(string) | CIDR blocks for private subnets | `["10.0.11.0/24", "10.0.12.0/24", "10.0.13.0/24"]` |
| `subnet_count` | number | Number of subnets per category | `3` |
| `key_name` | string | SSH key pair name for EC2 | `my-key-pair` |
| `db_name` | string | Database name (sensitive) | `csye6225` |
| `db_user` | string | Database username (sensitive) | `csye6225` |
| `domain_name` | string | Route53 domain name | `example.com` |
| `ssl_certificate_arn` | string | ARN of SSL certificate in ACM | `arn:aws:acm:...` |

#### Optional Variables (With Defaults)

| Variable | Type | Default | Description |
|----------|------|---------|-------------|
| `aws_profile` | string | `null` | AWS CLI profile to use |
| `dev_account_ID` | string | `null` | AWS Dev Account ID for AMI lookup |
| `instance_type` | string | `t2.micro` | EC2 instance type |
| `root_volume_size` | number | `25` | Root volume size in GB |
| `root_volume_type` | string | `gp2` | EBS volume type |

**Note**: `db_password` is no longer a variable - it's auto-generated using the `random_password` resource for security.

### Sample terraform.tfvars

```hcl
# Required Variables
aws_region           = "us-east-1"
vpc_name             = "csye6225-vpc"
vpc_cidr             = "10.0.0.0/16"
subnet_count         = 3
public_subnet_cidrs  = ["10.0.1.0/24", "10.0.2.0/24", "10.0.3.0/24"]
private_subnet_cidrs = ["10.0.11.0/24", "10.0.12.0/24", "10.0.13.0/24"]
key_name             = "my-ec2-key"
db_name              = "csye6225"
db_user              = "csye6225"
domain_name          = "demo.example.com"

# Optional Variables
aws_profile         = "dev"
dev_account_ID      = "123456789012"
instance_type       = "t2.micro"
root_volume_size    = 25
root_volume_type    = "gp2"
```

### Outputs

After successful deployment, Terraform exports:

| Output | Description | Sensitivity | Usage |
|--------|-------------|-------------|-------|
| `rds_endpoint` | RDS instance endpoint address | Sensitive | Application database connection |
| `s3_bucket_name` | S3 bucket name for file storage | No | Application configuration |
| `ec2_public_ip` | EC2 instance public IP address | No | SSH access, debugging |

Access outputs:
```bash
terraform output
terraform output -json
terraform output s3_bucket_name
```

## Usage

### 1. Initialize Terraform
Download provider plugins and initialize backend:
```bash
terraform init
```

### 2. Format and Validate
Ensure code formatting and configuration validity:
```bash
terraform fmt
terraform validate
```

### 3. Preview Changes
Review planned infrastructure changes:
```bash
terraform plan
```

For specific variable file:
```bash
terraform plan -var-file="dev.tfvars"
```

### 4. Apply Configuration
Create/update infrastructure:
```bash
terraform apply
```

Auto-approve (use with caution):
```bash
terraform apply -auto-approve
```

### 5. Destroy Resources
Remove all managed infrastructure:
```bash
terraform destroy
```

**Warning**: This will permanently delete all resources including data. Back up any important information first.

## Resource Dependencies

### Dependency Graph
```
VPC
├── Internet Gateway
├── Public Subnets → Public Route Table → Public Routes
│   ├── Load Balancer Security Group → Application Load Balancer
│   │   └── Target Group → Auto Scaling Group
│   └── Application Security Group → Launch Template → Auto Scaling Group
└── Private Subnets → Private Route Table
    └── DB Subnet Group → DB Parameter Group
        └── Database Security Group → RDS Instance

IAM Role → IAM Policies → IAM Instance Profile → Launch Template

Random UUID → S3 Bucket → Launch Template User Data
Random Password → RDS Instance → Launch Template User Data

Route53 Hosted Zone (existing) → Route53 A Record → Application Load Balancer

Auto Scaling Group → CloudWatch Alarms → Auto Scaling Policies
Launch Template (depends_on: RDS, S3)
Route53 A Record (depends_on: ALB)
```

### Explicit Dependencies
- Launch template waits for: RDS instance, S3 bucket (via `depends_on`)
- Route53 A record waits for: Application Load Balancer (via `depends_on`)
- Auto Scaling Group references: Launch template, Target group, Public subnets
- Application Load Balancer references: Load balancer security group, Public subnets

### Data Flow
1. **RDS Credentials**: Random password → RDS → Launch template user data → `/opt/csye6225/app.env` on each instance
2. **S3 Configuration**: Random UUID → S3 bucket → Launch template user data → Environment variable on each instance
3. **DNS Resolution**: ALB DNS name → Route53 A record (alias) → Domain name
4. **Traffic Flow**: Client → Route53 → ALB → Target Group → Auto Scaling Group instances (port 8080)
5. **IAM Permissions**: IAM role → Launch template → ASG instances → S3/CloudWatch API access
6. **Auto Scaling**: CloudWatch CPU metrics → Alarms → Scaling policies → ASG (add/remove instances)

## CI/CD Pipeline

### GitHub Actions Workflow
- **File**: `.github/workflows/terraform-ci.yml`
- **Trigger**: Pull requests to main branch
- **Terraform Version**: 1.5.0
- **Checks Performed**:
  1. Terraform initialization (`terraform init`)
  2. Format validation (`terraform fmt -check -recursive`)
  3. Configuration validation (`terraform validate`)

### Branch Protection
Main branch requires:
- Pull request before merging
- All terraform-checks status to pass
- Branch must be up to date with main

### Development Workflow
1. Create feature branch from main
2. Make infrastructure changes
3. Commit and push to feature branch
4. Open pull request to main
5. Automated CI checks run
6. Review and merge after approval
7. Manually apply changes to AWS (terraform apply)

## Security Considerations

### Implemented Security Features
- **Database Security**:
  - Auto-generated passwords (16 characters with special chars)
  - No manual password in version control
  - RDS storage encryption enabled
  - Database in private subnets only
  - Security group restricts access to app tier only

- **Storage Security**:
  - S3 server-side encryption (AES256)
  - All public access blocked
  - Bucket policy prevents public exposure

- **Access Control**:
  - IAM least privilege (scoped to specific S3 bucket)
  - Instance profile instead of hardcoded credentials
  - Sensitive variables marked in Terraform

- **Network Security**:
  - Public/private subnet segregation
  - Database not publicly accessible
  - Security groups control traffic flow

### Security Improvements for Production
1. **Network**:
   - Restrict SSH (port 22) to specific IP ranges
   - Add NAT Gateway for private subnet outbound access
   - Enable VPC Flow Logs
   - Consider AWS WAF for application protection

2. **Database**:
   - Enable Multi-AZ deployment
   - Configure automated backups with longer retention
   - Set up RDS snapshots
   - Enable Performance Insights

3. **Application**:
   - Restrict application ports to load balancer only
   - Implement Auto Scaling Groups
   - Add Application Load Balancer
   - Configure SSL/TLS certificates

4. **Monitoring**:
   - Set up CloudWatch alarms (CPU, memory, disk)
   - Configure SNS notifications
   - Enable AWS CloudTrail for audit logging
   - Implement log aggregation

5. **Secrets Management**:
   - Use AWS Secrets Manager for RDS credentials
   - Rotate credentials automatically
   - Use Parameter Store for configuration

## Troubleshooting

### Common Issues

#### 1. Terraform Init Fails
```bash
# Clear Terraform cache
rm -rf .terraform .terraform.lock.hcl
terraform init
```

#### 2. AMI Not Found
- Ensure `dev_account_ID` is correct
- Verify AMI with name pattern `csye6225-app-*` exists in the dev account
- Check AMI is shared with the deployment account

#### 3. Route53 Hosted Zone Not Found
- Verify hosted zone exists for the domain
- Check domain name spelling in `terraform.tfvars`
- Ensure AWS credentials have Route53 read permissions

#### 4. RDS Creation Timeout
- RDS can take 10-15 minutes to create
- Increase timeout in `rds.tf` if needed
- Check AWS service health dashboard

#### 5. EC2 User Data Not Executing
- SSH into instance: `ssh -i <key>.pem ec2-user@<public-ip>`
- Check logs: `sudo cat /var/log/cloud-init-output.log`
- Verify IAM instance profile is attached
- Check S3 and RDS resources exist

#### 6. S3 Access Denied
- Verify IAM role has correct S3 permissions
- Check bucket name in environment variables
- Ensure instance profile is attached to EC2

### Debugging Commands

```bash
# Check Terraform state
terraform state list
terraform state show aws_instance.webapp

# Validate Terraform configuration
terraform validate

# Format all Terraform files
terraform fmt -recursive

# Show planned changes without applying
terraform plan -out=tfplan
terraform show tfplan

# SSH to EC2 instance
ssh -i ~/.ssh/<key>.pem ec2-user@$(terraform output -raw ec2_public_ip)

# Check application logs
ssh ... 'sudo journalctl -u webapp -f'

# Verify CloudWatch Agent
ssh ... 'sudo /opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl -a query'
```

## Cost Estimation

### Monthly AWS Costs (Approximate)
- **EC2 t2.micro**: ~$8.50/month (730 hours)
- **RDS db.t3.micro**: ~$12.50/month (single AZ)
- **EBS Storage**: ~$2.50/month (25GB gp2)
- **S3 Standard**: ~$0.023/GB stored + requests
- **Data Transfer**: ~$0.09/GB outbound after 1GB free
- **Route53**: ~$0.50/month per hosted zone + $0.40/million queries

**Estimated Total**: ~$25-30/month (excluding data transfer and storage usage)

### Cost Optimization Tips
- Use t3.micro instead of t2.micro for better performance/cost
- Enable S3 Intelligent-Tiering or lifecycle policies
- Use Reserved Instances for 1-year commitment (40-60% savings)
- Monitor CloudWatch metrics to rightsize instances
- Delete unused snapshots and AMIs
- Use AWS Cost Explorer and set up billing alarms

## File Structure

```
tf-aws-infra-02/
├── .github/
│   └── workflows/
│       └── terraform-ci.yml       # CI/CD pipeline configuration
├── main.tf                        # VPC, networking, provider config
├── variables.tf                   # Input variable definitions
├── ec2.tf                         # EC2 instance configuration
├── rds.tf                         # RDS database setup
├── security_groups.tf             # Security group rules
├── iam.tf                         # IAM roles and policies
├── s3.tf                          # S3 bucket configuration
├── route53.tf                     # DNS configuration
├── README.md                      # This documentation
├── .gitignore                     # Git ignore rules
├── .terraform.lock.hcl            # Provider version lock
├── qodana.yaml                    # Code quality configuration
└── terraform.tfvars               # Variable values (DO NOT commit)
```

## Recent Changes

### v2.0 - Security Enhancement (Latest)
- **Database Password Auto-Generation**: Removed manual `db_password` variable
  - Added `random_password` resource (16 chars, special chars)
  - Updated EC2 user data to use `random_password.db_password.result`
  - Updated RDS instance to use auto-generated password
  - Improved security by eliminating password in tfvars files
- **Files Modified**: `ec2.tf`, `rds.tf`, `variables.tf`

### v1.3 - Route53 Integration
- Added `route53.tf` with DNS A record configuration
- Enhanced IAM role with CloudWatch permissions
- Added `domain_name` variable for DNS setup
- Improved monitoring capabilities

### v1.2 - Full Stack Implementation
- Added complete RDS MySQL database infrastructure
- Added S3 bucket with encryption and lifecycle policies
- Added IAM roles and policies for EC2 permissions
- Updated EC2 user data with database and S3 configuration
- Added outputs for RDS endpoint, S3 bucket, and EC2 IP

### v1.1 - EC2 Integration
- Added EC2 instance with custom AMI lookup
- Added application security group
- Configured CloudWatch Agent in user data

### v1.0 - Initial Release
- Basic VPC networking (VPC, subnets, IGW, route tables)
- Multi-AZ architecture with public and private subnets
- CI/CD with GitHub Actions

## Contributing

This is a course assignment project. If you're working on a similar assignment:
1. Use this as reference, but write your own code
2. Understand each resource and why it's configured that way
3. Adapt to your specific requirements
4. Follow your institution's academic integrity policies

## Support and Documentation

### Terraform Resources
- [Terraform AWS Provider Documentation](https://registry.terraform.io/providers/hashicorp/aws/latest/docs)
- [Terraform Language Documentation](https://www.terraform.io/language)
- [Terraform CLI Commands](https://www.terraform.io/cli/commands)

### AWS Resources
- [AWS VPC Documentation](https://docs.aws.amazon.com/vpc/)
- [AWS EC2 Documentation](https://docs.aws.amazon.com/ec2/)
- [AWS RDS Documentation](https://docs.aws.amazon.com/rds/)
- [AWS S3 Documentation](https://docs.aws.amazon.com/s3/)
- [AWS IAM Best Practices](https://docs.aws.amazon.com/IAM/latest/UserGuide/best-practices.html)

## License

This project is created for educational purposes as part of CSYE 6225 coursework.

## Author

**Arundhati Bandopadhyaya**
NUID: 002313855
Course: CSYE 6225 - Network Structures and Cloud Computing
Northeastern University

---

**Last Updated**: November 2024
**Terraform Version**: 1.5.0
**AWS Provider Version**: ~> 5.0
