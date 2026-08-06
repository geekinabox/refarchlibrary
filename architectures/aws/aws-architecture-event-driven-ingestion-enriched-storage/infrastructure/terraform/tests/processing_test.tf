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

module "ingestion_ingress_test" {
  source = "../../modules/ingestion-ingress"

  project_name = "edies-test"
  environment  = "dev"
  tags = {
    Project     = "EventDrivenIngestionEnrichedStorage"
    Environment = "test"
    ManagedBy   = "terraform"
    Domain      = "test"
  }
  landing_bucket_id               = module.ingestion_storage_test.landing_bucket_id
  landing_bucket_arn              = module.ingestion_storage_test.landing_bucket_arn
  kms_key_arn                     = module.ingestion_storage_test.kms_key_arn
  kms_key_id                      = module.ingestion_storage_test.kms_key_id
  vpc_id                          = "vpc-00000000"
  private_subnet_ids              = ["subnet-00000000", "subnet-00000001"]
  enrichment_queue_url            = module.ingestion_messaging_test.queue_url
  enrichment_queue_arn            = module.ingestion_messaging_test.queue_arn
  state_table_name                = module.ingestion_enrichment_test.state_table_name
  state_table_arn                 = module.ingestion_enrichment_test.state_table_arn
  textract_sns_topic_arn          = module.ingestion_enrichment_test.textract_sns_topic_arn
  presigned_url_lambda_source_dir = abspath("${path.root}/../../apps/presigned-url-lambda")
  validation_lambda_source_dir    = abspath("${path.root}/../../apps/validation-lambda")
  max_object_size_bytes           = 104857600
  validation_concurrency_limit    = 100
}

module "ingestion_processing_test" {
  source = "../../modules/ingestion-processing"

  project_name = "edies-test"
  environment  = "dev"
  tags = {
    Project     = "EventDrivenIngestionEnrichedStorage"
    Environment = "test"
    ManagedBy   = "terraform"
    Domain      = "test"
  }
  vpc_id               = "vpc-00000000"
  private_subnet_ids   = ["subnet-00000000", "subnet-00000001"]
  kms_key_arn          = module.ingestion_storage_test.kms_key_arn
  kms_key_id           = module.ingestion_storage_test.kms_key_id
  landing_bucket_id    = module.ingestion_storage_test.landing_bucket_id
  landing_bucket_arn   = module.ingestion_storage_test.landing_bucket_arn
  enrichment_queue_url = module.ingestion_messaging_test.queue_url
  enrichment_queue_arn = module.ingestion_messaging_test.queue_arn
  state_table_name     = module.ingestion_enrichment_test.state_table_name
  state_table_arn      = module.ingestion_enrichment_test.state_table_arn
  event_bus_arn        = module.ingestion_ingress_test.event_bus_arn
  event_bus_name       = module.ingestion_ingress_test.event_bus_name
  container_image      = "public.ecr.aws/lambda/nodejs:18"
}

output "test_processing_cluster_name" {
  value = module.ingestion_processing_test.cluster_name
}

output "test_processing_service_name" {
  value = module.ingestion_processing_test.service_name
}

output "test_consumer_task_role_arn" {
  value = module.ingestion_processing_test.consumer_task_role_arn
}