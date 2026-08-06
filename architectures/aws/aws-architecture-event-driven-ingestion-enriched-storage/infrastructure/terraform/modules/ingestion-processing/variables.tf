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

variable "vpc_id" {
  description = "VPC ID for Fargate tasks"
  type        = string
}

variable "private_subnet_ids" {
  description = "List of private subnet IDs for Fargate tasks"
  type        = list(string)
}

variable "kms_key_arn" {
  description = "KMS key ARN for encryption"
  type        = string
}

variable "kms_key_id" {
  description = "KMS key ID"
  type        = string
}

variable "landing_bucket_id" {
  description = "Landing S3 bucket ID"
  type        = string
}

variable "landing_bucket_arn" {
  description = "Landing S3 bucket ARN"
  type        = string
}

variable "enrichment_queue_url" {
  description = "SQS queue URL for consumer polling"
  type        = string
}

variable "enrichment_queue_arn" {
  description = "SQS queue ARN for consumer IAM permissions"
  type        = string
}

variable "state_table_name" {
  description = "DynamoDB state table name"
  type        = string
}

variable "state_table_arn" {
  description = "DynamoDB state table ARN"
  type        = string
}

variable "event_bus_arn" {
  description = "EventBridge custom bus ARN for domain event emission"
  type        = string
}

variable "event_bus_name" {
  description = "EventBridge custom bus name"
  type        = string
}

variable "container_image" {
  description = "ECR container image URI for the processing consumer"
  type        = string
}

variable "consumer_cpu" {
  description = "Fargate task CPU units (512, 1024, 2048)"
  type        = number
  default     = 1024
}

variable "consumer_memory" {
  description = "Fargate task memory in MiB (1024, 2048, 4096)"
  type        = number
  default     = 2048
}

variable "consumer_min_capacity" {
  description = "Minimum number of Fargate tasks"
  type        = number
  default     = 1
}

variable "consumer_max_capacity" {
  description = "Maximum number of Fargate tasks"
  type        = number
  default     = 10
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

variable "alarm_actions" {
  description = "ARNs for CloudWatch alarm actions (SNS topics)"
  type        = list(string)
  default     = []
}

variable "a2i_flow_definition_arn" {
  description = "ARN of the Amazon A2I flow definition for human review tasks. Leave empty to skip A2I human loop creation."
  type        = string
  default     = ""
}

variable "consumer_ephemeral_storage_gb" {
  description = "Size in GiB for the Fargate task ephemeral storage (21-200 GB)"
  type        = number
  default     = 21
}

variable "secret_recovery_window" {
  description = "Recovery window in days for Secrets Manager secrets (0 for no recovery, 7-30 for recovery)"
  type        = number
  default     = 7
}