resource "random_id" "bucket_suffix" {
  count       = length(var.regions)
  byte_length = 4
}

# us-east-1

resource "awscc_s3_bucket" "s3_us_east_1" {
  bucket_name = "${var.bucket_name_prefix}-${var.regions[0]}-${random_id.bucket_suffix[0].hex}"
}

resource "aws_s3_bucket_versioning" "s3_us_east_1" {
  bucket = awscc_s3_bucket.s3_us_east_1.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "s3_us_east_1" {
  bucket = awscc_s3_bucket.s3_us_east_1.id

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

# us-west-2

resource "awscc_s3_bucket" "s3_us_west_2" {
  provider    = awscc.us_west_2
  bucket_name = "${var.bucket_name_prefix}-${var.regions[1]}-${random_id.bucket_suffix[1].hex}"
}

resource "aws_s3_bucket_versioning" "s3_us_west_2" {
  provider = aws.us_west_2
  bucket   = awscc_s3_bucket.s3_us_west_2.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "s3_us_west_2" {
  provider = aws.us_west_2
  bucket   = awscc_s3_bucket.s3_us_west_2.id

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

# replication us-east-1 -> us-west-2

data "aws_iam_role" "replication" {
  name = var.replication_role_name
}

resource "aws_s3_bucket_replication_configuration" "east_to_west" {
  count = var.enable_replication ? 1 : 0

  # replication needs versioning on both buckets first
  depends_on = [aws_s3_bucket_versioning.s3_us_east_1, aws_s3_bucket_versioning.s3_us_west_2]

  bucket = awscc_s3_bucket.s3_us_east_1.id
  role   = data.aws_iam_role.replication.arn

  rule {
    id     = "replicate-all"
    status = "Enabled"
    filter {}

    delete_marker_replication {
      status = "Enabled"
    }

    destination {
      bucket        = awscc_s3_bucket.s3_us_west_2.arn
      storage_class = "STANDARD"
    }
  }
}
