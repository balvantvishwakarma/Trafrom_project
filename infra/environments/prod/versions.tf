terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.5"
    }
  }

  # Uncomment and configure after creating the S3 bucket + lock table.
  # backend "s3" {
  #   bucket         = "YOUR_ORG-tfstate-prod"
  #   key            = "three-tier/prod/terraform.tfstate"
  #   region         = "ap-south-1"
  #   dynamodb_table = "YOUR_ORG-tf-locks"
  #   encrypt        = true
  # }
}
