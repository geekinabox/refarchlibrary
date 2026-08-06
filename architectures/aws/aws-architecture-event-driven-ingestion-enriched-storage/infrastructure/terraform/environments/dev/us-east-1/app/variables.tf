variable "environment" {
  description = "Deployment environment"
  type        = string
  default     = "dev"
}

variable "aws_region" {
  description = "AWS region"
  type        = string
  default     = "us-east-1"
}

variable "vpc_id" {
  description = "VPC ID for Lambda and Fargate networking"
  type        = string
}

variable "private_subnet_ids" {
  description = "List of private subnet IDs"
  type        = list(string)
}

variable "force_destroy_bucket" {
  description = "Allow force destruction of S3 buckets"
  type        = bool
  default     = true
}

variable "consumer_container_image" {
  description = "ECR container image URI for the processing Fargate consumer"
  type        = string
}

variable "consumer_min_capacity" {
  description = "Minimum number of Fargate consumer tasks"
  type        = number
  default     = 1
}

variable "consumer_max_capacity" {
  description = "Maximum number of Fargate consumer tasks"
  type        = number
  default     = 10
}

variable "alarm_actions" {
  description = "ARNs for CloudWatch alarm notifications (SNS topics)"
  type        = list(string)
  default     = []
}