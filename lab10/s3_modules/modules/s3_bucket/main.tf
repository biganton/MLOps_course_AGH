terraform {
  required_providers {
    aws = {
      source = "hashicorp/aws"
    }
    awscc = {
      source = "hashicorp/awscc"
    }
  }
}

# awscc instead of aws_s3_bucket, because aws_s3_bucket fails in AWS Academy
# (reading the Object Lock config is blocked by the organization policy)
resource "awscc_s3_bucket" "this" {
  bucket_name = "${var.bucket_name_prefix}-${var.region}-${var.random_suffix}"
}

resource "aws_s3_bucket_versioning" "this" {
  bucket = awscc_s3_bucket.this.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "this" {
  bucket = awscc_s3_bucket.this.id

  rule {
    id     = "transition-to-glacier"
    status = "Enabled"
    filter {}

    transition {
      days          = var.lifecycle_days
      storage_class = var.lifecycle_storage_class
    }
  }
}
