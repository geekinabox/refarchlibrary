terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

module "ingestion_storage_test" {
  source = "../../modules/ingestion-storage"

  project_name = "edies-test"
  environment  = "dev"
  tags = {
    Project     = "EventDrivenIngestionEnrichedStorage"
    Environment = "test"
    ManagedBy   = "terraform"
    Domain      = "test"
  }
  force_destroy_bucket = true
}

output "test_bucket_id" {
  value = module.ingestion_storage_test.landing_bucket_id
}

output "test_bucket_arn" {
  value = module.ingestion_storage_test.landing_bucket_arn
}

output "test_kms_key_arn" {
  value = module.ingestion_storage_test.kms_key_arn
}