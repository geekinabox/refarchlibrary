variable "name_prefix" {
  description = "Prefix applied to all App Service resource names"
  type        = string
}

variable "resource_group_name" {
  description = "Resource group for App Service resources"
  type        = string
}

variable "location" {
  description = "Azure region for App Service resources"
  type        = string
}

variable "tags" {
  description = "Tags applied to all resources"
  type        = map(string)
  default     = {}
}

variable "sku_name" {
  description = "SKU name for the App Service Plan"
  type        = string
  default     = "P1v3"

  validation {
    condition     = can(regex("^P[0-9]v3$", var.sku_name))
    error_message = "SKU must be a Premium v3 tier (e.g., P1v3, P2v3, P3v3)."
  }
}

variable "zone_balancing_enabled" {
  description = "Enable zone balancing for the App Service Plan"
  type        = bool
  default     = true
}

variable "minimum_instance_count" {
  description = "Minimum number of worker instances"
  type        = number
  default     = 3

  validation {
    condition     = var.minimum_instance_count >= 1
    error_message = "Minimum instance count must be at least 1."
  }
}

variable "dotnet_version" {
  description = ".NET runtime version for the Linux web app"
  type        = string
  default     = "8.0"
}

variable "always_on" {
  description = "Enable always-on for the web app"
  type        = bool
  default     = true
}

variable "health_check_path" {
  description = "Path used by health checks"
  type        = string
  default     = "/health/ready"
}

variable "vnet_integration_subnet_id" {
  description = "Subnet ID for VNet integration. Null disables VNet integration"
  type        = string
  default     = null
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

variable "key_vault_id" {
  description = "Key Vault ID for RBAC role assignment. Null skips assignment"
  type        = string
  default     = null
}

variable "redis_connection_string" {
  description = "Redis connection string for the App Service connection string setting"
  type        = string
  default     = ""
  sensitive   = true
}

variable "cosmos_endpoint" {
  description = "Cosmos DB account endpoint URI for app settings"
  type        = string
  default     = ""
}

variable "cosmos_database_name" {
  description = "Cosmos DB database name for app settings"
  type        = string
  default     = ""
}

variable "service_bus_namespace" {
  description = "Service Bus namespace fully qualified domain name for app settings"
  type        = string
  default     = ""
}

variable "key_vault_uri" {
  description = "Key Vault URI for Key Vault references in app settings. Null disables Key Vault references"
  type        = string
  default     = null
}

variable "app_settings" {
  description = "Additional app settings to configure on the web app (merged with defaults)"
  type        = map(string)
  default     = {}
}