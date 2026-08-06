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

variable "visibility_timeout_seconds" {
  description = "SQS visibility timeout (6x p99 consumer processing time)"
  type        = number
  default     = 360
}

variable "max_receive_count" {
  description = "Maximum receives before message goes to DLQ"
  type        = number
  default     = 5
}

variable "allowed_producer_arns" {
  description = "List of IAM ARNs allowed to send messages to the primary queue"
  type        = list(string)
  default     = []
}

variable "allowed_consumer_arns" {
  description = "List of IAM ARNs allowed to consume from the primary queue"
  type        = list(string)
  default     = []
}

variable "alarm_actions" {
  description = "ARNs for CloudWatch alarm actions (SNS topics)"
  type        = list(string)
  default     = []
}