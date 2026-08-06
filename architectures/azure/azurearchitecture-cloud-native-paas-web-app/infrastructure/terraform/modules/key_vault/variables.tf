variable "name_prefix" {
  description = "Prefix applied to Key Vault resource names"
  type        = string
}

variable "resource_group_name" {
  description = "Resource group for Key Vault resources"
  type        = string
}

variable "location" {
  description = "Azure region for Key Vault"
  type        = string
}

variable "tags" {
  description = "Tags applied to all resources"
  type        = map(string)
  default     = {}
}

variable "soft_delete_retention_days" {
  description = "Soft delete retention days for Key Vault"
  type        = number
  default     = 7

  validation {
    condition     = contains([7, 14, 21, 28, 35, 42, 49, 56, 63, 70, 77, 84, 91], var.soft_delete_retention_days)
    error_message = "Soft delete retention days must be between 7 and 91 days."
  }
}

variable "purge_protection_enabled" {
  description = "Enable purge protection for Key Vault"
  type        = bool
  default     = false
}

variable "redis_connection_string" {
  description = "Redis connection string to store as a Key Vault secret"
  type        = string
  default     = ""
  sensitive   = true
}

variable "cosmos_endpoint" {
  description = "Cosmos DB endpoint URI to store as a Key Vault secret"
  type        = string
  default     = ""
}

variable "cosmos_database_name" {
  description = "Cosmos DB database name to store as a Key Vault secret"
  type        = string
  default     = ""
}

variable "service_bus_connection_string" {
  description = "Service Bus connection string to store as a Key Vault secret"
  type        = string
  default     = ""
  sensitive   = true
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