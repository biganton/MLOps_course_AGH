output "bucket_arns" {
  value = {
    "${var.regions[0]}" = awscc_s3_bucket.s3_us_east_1.arn,
    "${var.regions[1]}" = awscc_s3_bucket.s3_us_west_2.arn,
  }
}

output "bucket_regions" {
  value = {
    "${awscc_s3_bucket.s3_us_east_1.id}" = var.regions[0],
    "${awscc_s3_bucket.s3_us_west_2.id}" = var.regions[1],
  }
}

output "replication_status" {
  value = {
    "${awscc_s3_bucket.s3_us_east_1.id}" = var.enable_replication ? "source, replicates to ${awscc_s3_bucket.s3_us_west_2.id}" : "disabled",
    "${awscc_s3_bucket.s3_us_west_2.id}" = var.enable_replication ? "replica of ${awscc_s3_bucket.s3_us_east_1.id}" : "disabled",
  }
}
