variable "name_prefix" {
  description = "Prefix applied to Cosmos DB resource names"
  type        = string
}

variable "resource_group_name" {
  description = "Resource group for Cosmos DB resources"
  type        = string
}

variable "primary_location" {
  description = "Primary Azure region for the Cosmos DB account"
  type        = string
}

variable "locations" {
  description = "List of Azure regions for the Cosmos DB account (first is primary with failover priority 0)"
  type        = list(string)
}

variable "tags" {
  description = "Tags applied to all resources"
  type        = map(string)
  default     = {}
}

variable "consistency_level" {
  description = "Default consistency level for the Cosmos DB account"
  type        = string
  default     = "Session"

  validation {
    condition     = contains(["Strong", "BoundedStaleness", "Session", "ConsistentPrefix", "Eventual"], var.consistency_level)
    error_message = "Consistency level must be one of: Strong, BoundedStaleness, Session, ConsistentPrefix, Eventual."
  }
}

variable "max_staleness_prefix_seconds" {
  description = "Max staleness interval in seconds for BoundedStaleness consistency"
  type        = number
  default     = 300
}

variable "max_staleness_prefix_count" {
  description = "Max staleness prefix (request count) for BoundedStaleness consistency"
  type        = number
  default     = 100000
}

variable "database_name" {
  description = "Name of the Cosmos DB SQL database"
  type        = string
  default     = "refarchdb"
}

variable "containers" {
  description = "List of containers to create in the database"
  type = list(object({
    name                     = string
    partition_key_path       = string
    partition_key_version    = optional(number, 2)
    autoscale_max_throughput = optional(number, 4000)
    default_ttl              = optional(number, -1)
  }))
  default = [
    {
      name               = "profiles"
      partition_key_path = "/customerId"
    }
  ]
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