variable "aws_region" {
  type        = string
  description = "AWS region"
  default     = "ap-south-1"
}

variable "project_name" {
  type        = string
  description = "Short project name used in resource prefixes"
  default     = "three-tier"
}

variable "vpc_cidr" {
  type    = string
  default = "10.20.0.0/16"
}

variable "public_subnet_cidrs" {
  type    = list(string)
  default = ["10.20.0.0/24", "10.20.1.0/24"]
}

variable "private_app_subnet_cidrs" {
  type    = list(string)
  default = ["10.20.10.0/24", "10.20.11.0/24"]
}

variable "private_db_subnet_cidrs" {
  type    = list(string)
  default = ["10.20.20.0/24", "10.20.21.0/24"]
}

variable "single_nat_gateway" {
  type        = bool
  description = "true = cheaper single NAT; false = NAT per AZ (recommended HA for critical prod)"
  default     = true
}

variable "alb_ingress_cidrs" {
  type        = list(string)
  description = "Who can reach the ALB. Prefer VPN/office CIDRs instead of 0.0.0.0/0 when possible."
  default     = ["0.0.0.0/0"]
}

variable "app_instance_type" {
  type    = string
  default = "t3.micro"
}

variable "asg_desired" {
  type    = number
  default = 2
}

variable "asg_min" {
  type    = number
  default = 2
}

variable "asg_max" {
  type    = number
  default = 4
}

variable "db_instance_class" {
  type    = string
  default = "db.t3.micro"
}

variable "db_multi_az" {
  type        = bool
  description = "RDS Multi-AZ — production recommended, higher cost"
  default     = true
}

variable "db_deletion_protection" {
  type    = bool
  default = true
}

variable "db_skip_final_snapshot" {
  type    = bool
  default = false
}

variable "health_check_path" {
  type    = string
  default = "/"
}
