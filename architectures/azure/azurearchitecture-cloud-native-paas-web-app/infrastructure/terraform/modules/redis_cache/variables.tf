variable "name_prefix" {
  description = "Prefix applied to Redis Cache resource names"
  type        = string
}

variable "resource_group_name" {
  description = "Resource group for Redis Cache resources"
  type        = string
}

variable "location" {
  description = "Azure region for Redis Cache"
  type        = string
}

variable "tags" {
  description = "Tags applied to all resources"
  type        = map(string)
  default     = {}
}

variable "sku_name" {
  description = "SKU name for Redis Cache"
  type        = string
  default     = "Standard"

  validation {
    condition     = contains(["Basic", "Standard", "Premium"], var.sku_name)
    error_message = "SKU name must be Basic, Standard, or Premium."
  }
}

variable "family" {
  description = "Family for Redis Cache (C = Basic/Standard, P = Premium)"
  type        = string
  default     = "C"

  validation {
    condition     = contains(["C", "P"], var.family)
    error_message = "Family must be C (Basic/Standard) or P (Premium)."
  }
}

variable "capacity" {
  description = "Capacity (size) for Redis Cache"
  type        = number
  default     = 2

  validation {
    condition     = var.capacity >= 0 && var.capacity <= 6
    error_message = "Capacity must be between 0 and 6."
  }
}

variable "eviction_policy" {
  description = "Redis eviction policy"
  type        = string
  default     = "allkeys-lru"

  validation {
    condition     = contains(["allkeys-lru", "allkeys-random", "allkeys-lfu", "volatile-lru", "volatile-random", "volatile-lfu", "volatile-ttl", "noeviction"], var.eviction_policy)
    error_message = "Invalid eviction policy."
  }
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