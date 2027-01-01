terraform {
  required_version = "~> 1.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    awscc = {
      source  = "hashicorp/awscc"
      version = "~> 1.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.0"
    }
  }
}

provider "aws" {
  region = var.regions[0]
}

provider "aws" {
  alias  = "us_west_2"
  region = var.regions[1]
}

provider "awscc" {
  region = var.regions[0]
}

provider "awscc" {
  alias  = "us_west_2"
  region = var.regions[1]
}
