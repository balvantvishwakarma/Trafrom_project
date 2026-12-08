output "vpc_id" {
  description = "Production VPC ID"
  value       = module.vpc.vpc_id
}

output "public_subnet_ids" {
  value = module.vpc.public_subnet_ids
}

output "private_app_subnet_ids" {
  value = module.vpc.private_app_subnet_ids
}

output "private_db_subnet_ids" {
  value = module.vpc.private_db_subnet_ids
}

output "alb_dns_name" {
  description = "Open http://<this-dns>/ in browser after instances pass health checks"
  value       = module.alb.alb_dns_name
}

output "alb_url" {
  value = "http://${module.alb.alb_dns_name}"
}

output "asg_name" {
  value = module.compute.asg_name
}

output "db_endpoint" {
  description = "Private RDS endpoint (reachable only from app tier)"
  value       = module.rds.db_endpoint
}

output "db_secret_arn" {
  description = "Secrets Manager ARN for DB username/password"
  value       = module.rds.db_secret_arn
}

output "architecture_summary" {
  value = <<-EOT
    3-Tier Production Layout
    ------------------------
    Internet → ALB (public subnets)
            → ASG/EC2 (private app subnets) via SG
            → RDS PostgreSQL (private db subnets) via SG
    App access: SSM Session Manager (no SSH 22 from internet)
    DB creds: AWS Secrets Manager
  EOT
}
