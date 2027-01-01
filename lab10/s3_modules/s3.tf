resource "random_id" "bucket_suffix" {
  count = length(var.regions)
  keepers = {
    # suffix regenerates only when bucket_name_prefix changes, not on every apply
    bucket_name_prefix = var.bucket_name_prefix
  }
  byte_length = 6
}

# us-east-1 bucket, default providers
module "s3_us_east_1" {
  source             = "./modules/s3_bucket"
  bucket_name_prefix = var.bucket_name_prefix
  region             = var.regions[0]
  random_suffix      = random_id.bucket_suffix[0].hex
}

# us-west-2 bucket, providers with the us_west_2 alias
module "s3_us_west_2" {
  source = "./modules/s3_bucket"
  providers = {
    aws   = aws.us_west_2
    awscc = awscc.us_west_2
  }
  bucket_name_prefix = var.bucket_name_prefix
  region             = var.regions[1]
  random_suffix      = random_id.bucket_suffix[1].hex
  lifecycle_days     = 30
}
