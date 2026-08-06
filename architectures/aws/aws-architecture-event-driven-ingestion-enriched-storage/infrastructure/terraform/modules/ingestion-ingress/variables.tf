variable "project_name" {
  description = "Project name prefix for resource naming"
  type        = string
}

variable "environment" {
  description = "Deployment environment (dev, test, stage, prod)"
  type        = string
  validation {
    condition     = contains(["dev", "test", "stage", "prod"], var.environment)
    error_message = "Environment must be one of: dev, test, stage, prod."
  }
}

variable "tags" {
  description = "Common resource tags"
  type        = map(string)
}

variable "landing_bucket_id" {
  description = "Landing S3 bucket ID"
  type        = string
}

variable "landing_bucket_arn" {
  description = "Landing S3 bucket ARN"
  type        = string
}

variable "kms_key_arn" {
  description = "KMS key ARN for encryption"
  type        = string
}

variable "kms_key_id" {
  description = "KMS key ID"
  type        = string
}

variable "vpc_id" {
  description = "VPC ID for Lambda functions"
  type        = string
}

variable "private_subnet_ids" {
  description = "List of private subnet IDs for Lambda VPC attachment"
  type        = list(string)
}

variable "enrichment_queue_url" {
  description = "SQS queue URL for enrichment dispatch"
  type        = string
  default     = ""
}

variable "enrichment_queue_arn" {
  description = "SQS queue ARN for enrichment dispatch"
  type        = string
  default     = ""
}

variable "state_table_name" {
  description = "DynamoDB state table name for ingestion tracking"
  type        = string
  default     = ""
}

variable "state_table_arn" {
  description = "DynamoDB state table ARN"
  type        = string
  default     = ""
}

variable "textract_sns_topic_arn" {
  description = "SNS topic ARN for Textract async job completion"
  type        = string
  default     = ""
}

variable "presigned_url_lambda_source_dir" {
  description = "Path to the presigned URL Lambda source code directory"
  type        = string
}

variable "validation_lambda_source_dir" {
  description = "Path to the validation Lambda source code directory"
  type        = string
}

variable "validation_concurrency_limit" {
  description = "Reserved concurrency limit for the validation Lambda"
  type        = number
  default     = 100
}

variable "max_object_size_bytes" {
  description = "Maximum allowed object size in bytes before quarantine"
  type        = number
  default     = 104857600
}