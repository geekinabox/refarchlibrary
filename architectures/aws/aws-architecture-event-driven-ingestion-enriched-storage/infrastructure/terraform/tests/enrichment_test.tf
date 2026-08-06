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

module "ingestion_messaging_test" {
  source = "../../modules/ingestion-messaging"

  project_name = "edies-test"
  environment  = "dev"
  tags = {
    Project     = "EventDrivenIngestionEnrichedStorage"
    Environment = "test"
    ManagedBy   = "terraform"
    Domain      = "test"
  }
}

module "ingestion_enrichment_test" {
  source = "../../modules/ingestion-enrichment"

  project_name = "edies-test"
  environment  = "dev"
  tags = {
    Project     = "EventDrivenIngestionEnrichedStorage"
    Environment = "test"
    ManagedBy   = "terraform"
    Domain      = "test"
  }
  landing_bucket_id            = module.ingestion_storage_test.landing_bucket_id
  landing_bucket_arn           = module.ingestion_storage_test.landing_bucket_arn
  kms_key_arn                  = module.ingestion_storage_test.kms_key_arn
  kms_key_id                   = module.ingestion_storage_test.kms_key_id
  vpc_id                       = "vpc-00000000"
  private_subnet_ids           = ["subnet-00000000", "subnet-00000001"]
  enrichment_queue_url         = module.ingestion_messaging_test.queue_url
  enrichment_queue_arn         = module.ingestion_messaging_test.queue_arn
  enrichment_lambda_source_dir = abspath("${path.root}/../../apps/enrichment-lambda")
  pitr_enabled                 = true
}

output "test_enrichment_function_name" {
  value = module.ingestion_enrichment_test.enrichment_function_name
}

output "test_state_table_name" {
  value = module.ingestion_enrichment_test.state_table_name
}

output "test_textract_sns_topic_arn" {
  value = module.ingestion_enrichment_test.textract_sns_topic_arn
}