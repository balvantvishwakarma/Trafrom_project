variable "name_prefix" {
  type        = string
  description = "Prefix for resource names (e.g. myapp-prod)"
}

variable "vpc_cidr" {
  type        = string
  description = "CIDR block for the VPC"
}

variable "azs" {
  type        = list(string)
  description = "Availability Zones to use (minimum 2 for production)"

  validation {
    condition     = length(var.azs) >= 2
    error_message = "Production VPC requires at least 2 Availability Zones."
  }
}

variable "public_subnet_cidrs" {
  type        = list(string)
  description = "CIDRs for public subnets (ALB / NAT). One per AZ."
}

variable "private_app_subnet_cidrs" {
  type        = list(string)
  description = "CIDRs for private application subnets. One per AZ."
}

variable "private_db_subnet_cidrs" {
  type        = list(string)
  description = "CIDRs for private database subnets. One per AZ."
}

variable "enable_nat_gateway" {
  type        = bool
  description = "Create NAT Gateway(s) for private subnet egress"
  default     = true
}

variable "single_nat_gateway" {
  type        = bool
  description = "If true, one shared NAT (cheaper). If false, one NAT per AZ (HA, higher cost)."
  default     = true
}

variable "tags" {
  type        = map(string)
  description = "Common tags"
  default     = {}
}
