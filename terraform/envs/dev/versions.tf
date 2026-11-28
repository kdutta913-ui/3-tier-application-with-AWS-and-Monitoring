terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.81, < 6.0"
    }
  }

  # Remote state in S3. "use_lockfile" = S3 native locking (Terraform >= 1.10),
  # so two applies cannot run at once. No DynamoDB table needed.
  # Backend blocks cannot use variables: replace <ACCOUNT_ID> with yours
  # (the bootstrap step prints the exact bucket name).
  backend "s3" {
    bucket       = "ems-tfstate-452630322828"
    key          = "dev/terraform.tfstate"
    region       = "ap-south-1"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region = var.region

  # Every resource gets these tags: cost tracking and ownership.
  default_tags {
    tags = {
      Project     = "ems"
      Environment = var.environment
      ManagedBy   = "terraform"
    }
  }
}
