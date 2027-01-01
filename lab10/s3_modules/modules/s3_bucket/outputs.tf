output "bucket_id" {
  value = awscc_s3_bucket.this.id
}

output "bucket_arn" {
  value = awscc_s3_bucket.this.arn
}

output "bucket_region" {
  value = var.region
}
