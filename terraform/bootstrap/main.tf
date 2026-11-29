# BOOTSTRAP: creates the S3 bucket that stores Terraform state for everything
# else. Chicken-and-egg: this one uses LOCAL state, run once, then never again.
terraform {
  required_version = ">= 1.10"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.81, < 6.0"
    }
  }
}

provider "aws" {
  region = var.region
}

variable "region" {
  type    = string
  default = "ap-south-1"
}

data "aws_caller_identity" "current" {}

locals {
  # S3 bucket names are global, so include the account id to keep it unique.
  bucket_name = "ems-tfstate-${data.aws_caller_identity.current.account_id}"
}

resource "aws_s3_bucket" "state" {
  bucket = local.bucket_name

  # TEMPORARY, to delete the bucket. Restore both guards before reusing this:
  #   force_destroy = false, prevent_destroy = true
  # force_destroy empties all object versions so the bucket can be removed.
  force_destroy = true

  lifecycle {
    prevent_destroy = false
  }
}

# Versioning = every state change is kept, so a bad apply can be rolled back.
resource "aws_s3_bucket_versioning" "state" {
  bucket = aws_s3_bucket.state.id
  versioning_configuration {
    status = "Enabled"
  }
}

# State can contain secrets: encrypt at rest.
resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
  bucket = aws_s3_bucket.state.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# Never public.
resource "aws_s3_bucket_public_access_block" "state" {
  bucket                  = aws_s3_bucket.state.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

output "state_bucket" {
  value = aws_s3_bucket.state.id
}
