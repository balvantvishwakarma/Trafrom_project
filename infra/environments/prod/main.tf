data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  name_prefix = "${var.project_name}-prod"
  azs         = slice(data.aws_availability_zones.available.names, 0, 2)

  common_tags = {
    Project     = var.project_name
    Environment = "prod"
  }
}

################################################################################
# Networking — public / app / db tiers across 2 AZs
################################################################################

module "vpc" {
  source = "../../modules/vpc"

  name_prefix              = local.name_prefix
  vpc_cidr                 = var.vpc_cidr
  azs                      = local.azs
  public_subnet_cidrs      = var.public_subnet_cidrs
  private_app_subnet_cidrs = var.private_app_subnet_cidrs
  private_db_subnet_cidrs  = var.private_db_subnet_cidrs
  enable_nat_gateway       = true
  single_nat_gateway       = var.single_nat_gateway
  tags                     = local.common_tags
}

################################################################################
# Security groups — layered (ALB → App → DB)
################################################################################

module "security_groups" {
  source = "../../modules/security_groups"

  name_prefix       = local.name_prefix
  vpc_id            = module.vpc.vpc_id
  app_port          = 80
  db_port           = 5432
  alb_ingress_cidrs = var.alb_ingress_cidrs
  tags              = local.common_tags
}

################################################################################
# Web tier — Application Load Balancer
################################################################################

module "alb" {
  source = "../../modules/alb"

  name_prefix        = local.name_prefix
  vpc_id             = module.vpc.vpc_id
  public_subnet_ids  = module.vpc.public_subnet_ids
  security_group_id  = module.security_groups.alb_security_group_id
  app_port           = 80
  health_check_path  = var.health_check_path
  tags               = local.common_tags
}

################################################################################
# Application tier — Auto Scaling Group in private subnets
################################################################################

module "compute" {
  source = "../../modules/compute"

  name_prefix             = local.name_prefix
  private_app_subnet_ids = module.vpc.private_app_subnet_ids
  security_group_id      = module.security_groups.app_security_group_id
  target_group_arn       = module.alb.target_group_arn
  instance_type          = var.app_instance_type
  desired_capacity       = var.asg_desired
  min_size               = var.asg_min
  max_size               = var.asg_max
  app_port               = 80
  tags                   = local.common_tags
}

################################################################################
# Data tier — RDS PostgreSQL in private DB subnets
################################################################################

module "rds" {
  source = "../../modules/rds"

  name_prefix            = local.name_prefix
  private_db_subnet_ids = module.vpc.private_db_subnet_ids
  security_group_id     = module.security_groups.db_security_group_id
  instance_class        = var.db_instance_class
  multi_az              = var.db_multi_az
  deletion_protection   = var.db_deletion_protection
  skip_final_snapshot   = var.db_skip_final_snapshot
  tags                  = local.common_tags
}

################################################################################
# Basic CloudWatch alarm — ALB 5XX
################################################################################

resource "aws_cloudwatch_metric_alarm" "alb_5xx" {
  alarm_name          = "${local.name_prefix}-alb-5xx"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  metric_name         = "HTTPCode_Target_5XX_Count"
  namespace           = "AWS/ApplicationELB"
  period              = 60
  statistic           = "Sum"
  threshold           = 10
  treat_missing_data  = "notBreaching"
  alarm_description   = "ALB target 5XX spike"

  dimensions = {
    LoadBalancer = module.alb.alb_arn_suffix
  }

  tags = local.common_tags
}
