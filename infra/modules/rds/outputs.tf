output "db_instance_id" {
  value = aws_db_instance.this.id
}

output "db_endpoint" {
  value = aws_db_instance.this.address
}

output "db_port" {
  value = aws_db_instance.this.port
}

output "db_name" {
  value = aws_db_instance.this.db_name
}

output "db_secret_arn" {
  description = "Secrets Manager ARN with DB credentials"
  value       = aws_secretsmanager_secret.db.id
}

output "db_security_note" {
  value = "Credentials are in Secrets Manager; never commit DB passwords to Git."
}
