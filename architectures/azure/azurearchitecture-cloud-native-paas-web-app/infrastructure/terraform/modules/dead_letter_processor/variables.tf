variable "name_prefix" {
  description = "Prefix applied to dead-letter processor resource names"
  type        = string
}

variable "resource_group_name" {
  description = "Resource group for dead-letter processor resources"
  type        = string
}

variable "location" {
  description = "Azure region for dead-letter processor resources"
  type        = string
}

variable "tags" {
  description = "Tags applied to all resources"
  type        = map(string)
  default     = {}
}

variable "service_bus_namespace_id" {
  description = "ID of the Service Bus namespace for DLQ metric alerts"
  type        = string
  default     = null
}

variable "managed_identity_principal_id" {
  description = "Principal ID of the managed identity for Storage Blob Data Contributor assignment"
  type        = string
  default     = null
}

variable "action_group_id" {
  description = "ID of the Azure Monitor action group for DLQ alerts"
  type        = string
  default     = null
}

variable "alert_severity" {
  description = "Severity level for DLQ monitoring alerts"
  type        = number
  default     = 2

  validation {
    condition     = contains([0, 1, 2, 3, 4], var.alert_severity)
    error_message = "Alert severity must be between 0 (Critical) and 4 (Verbose)."
  }
}

variable "dlq_blob_count_threshold" {
  description = "Threshold for dead-letter blob count metric alert"
  type        = number
  default     = 100
}

variable "private_endpoint_subnet_id" {
  description = "Subnet ID for private endpoint. Null disables private endpoint creation"
  type        = string
  default     = null
}

variable "private_dns_zone_ids" {
  description = "List of private DNS zone IDs for the private endpoint"
  type        = list(string)
  default     = []
}