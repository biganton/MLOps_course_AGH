variable "bucket_name_prefix" {
  description = "Prefix of the bucket name"
  type        = string
}

variable "region" {
  description = "Region of the bucket (must match the provider passed to the module)"
  type        = string
}

variable "random_suffix" {
  description = "Random suffix that makes the bucket name globally unique"
  type        = string
}

variable "lifecycle_days" {
  description = "After how many days objects go to the cheaper storage class"
  type        = number
  default     = 90
}

variable "lifecycle_storage_class" {
  description = "Storage class for old objects"
  type        = string
  default     = "GLACIER"
}
