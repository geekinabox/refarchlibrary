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
  description = "SQS queue URL for normalized event dispatch"
  type        = string
}

variable "enrichment_queue_arn" {
  description = "SQS queue ARN for normalized event dispatch"
  type        = string
}

variable "enrichment_lambda_source_dir" {
  description = "Path to the enrichment Lambda source code directory"
  type        = string
}

variable "enrichment_concurrency_limit" {
  description = "Reserved concurrency for the enrichment Lambda"
  type        = number
  default     = 50
}

variable "pitr_enabled" {
  description = "Enable point-in-time recovery for the DynamoDB state table"
  type        = bool
  default     = true
}

variable "confidence_threshold_critical" {
  description = "Confidence threshold for critical fields (auto-accept above this)"
  type        = number
  default     = 0.95
}

variable "confidence_threshold_secondary" {
  description = "Confidence threshold for secondary fields"
  type        = number
  default     = 0.85
}

variable "confidence_threshold_low" {
  description = "Confidence threshold for low-impact fields"
  type        = number
  default     = 0.70
}