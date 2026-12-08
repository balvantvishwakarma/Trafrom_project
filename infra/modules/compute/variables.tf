variable "name_prefix" {
  type = string
}

variable "private_app_subnet_ids" {
  type = list(string)
}

variable "security_group_id" {
  type = string
}

variable "target_group_arn" {
  type = string
}

variable "instance_type" {
  type    = string
  default = "t3.micro"
}

variable "desired_capacity" {
  type    = number
  default = 2
}

variable "min_size" {
  type    = number
  default = 2
}

variable "max_size" {
  type    = number
  default = 4
}

variable "app_port" {
  type    = number
  default = 80
}

variable "user_data" {
  type        = string
  description = "Cloud-init / user data script"
  default     = null
}

variable "tags" {
  type    = map(string)
  default = {}
}
