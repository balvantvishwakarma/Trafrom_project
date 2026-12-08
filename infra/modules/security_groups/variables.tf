variable "name_prefix" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "app_port" {
  type        = number
  description = "Application listen port on EC2 instances"
  default     = 80
}

variable "db_port" {
  type        = number
  description = "Database port"
  default     = 5432
}

variable "alb_ingress_cidrs" {
  type        = list(string)
  description = "CIDRs allowed to hit the ALB (use your office/VPN CIDR in locked-down prod)"
  default     = ["0.0.0.0/0"]
}

variable "tags" {
  type    = map(string)
  default = {}
}
