variable "regions" {
  description = "Regions for the buckets, the first one is the replication source"
  type        = list(string)
  default     = ["us-east-1", "us-west-2"]
}

variable "bucket_name_prefix" {
  description = "Prefix of the bucket names"
  type        = string
  default     = "asmolka-lab10"
}

variable "lifecycle_days" {
  description = "After how many days objects go to the cheaper storage class"
  type        = number
  default     = 90
}

variable "lifecycle_storage_class" {
  description = "Storage class for old objects"
  type        = string
  default     = "GLACIER_IR"
}

variable "enable_replication" {
  description = "Replicate objects from the first region bucket to the second one"
  type        = bool
  default     = true
}

variable "replication_role_name" {
  description = "IAM role that S3 uses for replication (LabRole in AWS Academy)"
  type        = string
  default     = "LabRole"
}
