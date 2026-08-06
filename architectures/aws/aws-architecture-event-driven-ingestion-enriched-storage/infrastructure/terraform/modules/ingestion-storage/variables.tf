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

variable "force_destroy_bucket" {
  description = "Allow destruction of bucket with objects (dev only)"
  type        = bool
  default     = false
}

variable "landing_intelligent_tiering_days" {
  description = "Days after object creation to transition from landing/ to Intelligent-Tiering"
  type        = number
  default     = 30
}

variable "landing_glacier_ir_days" {
  description = "Days after object creation to transition to Glacier Instant Retrieval"
  type        = number
  default     = 90
}

variable "evidence_retention_days" {
  description = "Retention period for enriched/ evidence objects"
  type        = number
  default     = 90
}

variable "quarantine_retention_days" {
  description = "Retention period for quarantined objects"
  type        = number
  default     = 30
}

variable "archive_retention_days" {
  description = "Retention period for archive/ objects before deletion"
  type        = number
  default     = 2557
}