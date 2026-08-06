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

output "test_queue_url" {
  value = module.ingestion_messaging_test.queue_url
}

output "test_queue_arn" {
  value = module.ingestion_messaging_test.queue_arn
}

output "test_dlq_url" {
  value = module.ingestion_messaging_test.dlq_url
}

output "test_dlq_arn" {
  value = module.ingestion_messaging_test.dlq_arn
}