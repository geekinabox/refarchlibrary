variable "name_prefix" {
  description = "Prefix applied to all Service Bus resource names"
  type        = string
}

variable "resource_group_name" {
  description = "Resource group for Service Bus resources"
  type        = string
}

variable "location" {
  description = "Azure region for Service Bus"
  type        = string
}

variable "tags" {
  description = "Tags applied to all resources"
  type        = map(string)
  default     = {}
}

variable "capacity" {
  description = "Capacity (messaging units) for Premium SKU"
  type        = number
  default     = 1

  validation {
    condition     = contains([1, 2, 4, 8, 16], var.capacity)
    error_message = "Premium capacity must be 1, 2, 4, 8, or 16 messaging units."
  }
}

variable "max_delivery_count" {
  description = "Maximum delivery count before dead-lettering"
  type        = number
  default     = 10
}

variable "message_ttl" {
  description = "Default message TTL (ISO 8601 duration)"
  type        = string
  default     = "P7D"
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