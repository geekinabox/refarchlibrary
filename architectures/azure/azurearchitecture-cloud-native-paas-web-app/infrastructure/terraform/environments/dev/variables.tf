# ---------------------------------------------------------------------------
# Region configuration
# ---------------------------------------------------------------------------
variable "location" {
  description = "Azure region for resource group and primary resources"
  type        = string
}

variable "secondary_location" {
  description = "Azure region for secondary/origin resources. Empty string disables secondary"
  type        = string
  default     = ""
}

# ---------------------------------------------------------------------------
# Networking
# ---------------------------------------------------------------------------
variable "vnet_address_space" {
  description = "Address space for the regional VNet"
  type        = list(string)
  default     = ["10.0.0.0/16"]
}

variable "vnet_integration_subnet_prefixes" {
  description = "Address prefixes for the App Service VNet integration subnet"
  type        = list(string)
  default     = ["10.0.1.0/24"]
}

variable "private_endpoint_subnet_prefixes" {
  description = "Address prefixes for the private endpoint subnet"
  type        = list(string)
  default     = ["10.0.2.0/24"]
}

# ---------------------------------------------------------------------------
# DNS
# ---------------------------------------------------------------------------
variable "domain_name" {
  description = "DNS domain name (e.g., app.contoso.com)"
  type        = string
}

variable "create_www_record" {
  description = "Create a www subdomain CNAME/alias record"
  type        = bool
  default     = false
}

variable "use_alias_record" {
  description = "Use Azure alias A records instead of CNAME records"
  type        = bool
  default     = false
}

# ---------------------------------------------------------------------------
# Front Door origins (hostnames computed from App Service module)
# ---------------------------------------------------------------------------
variable "primary_origin_host_header" {
  description = "Host header sent to primary origin. Defaults to origin hostname if empty"
  type        = string
  default     = ""
}

variable "primary_private_link_id" {
  description = "Resource ID of private-link-enabled origin for primary region. Computed from App Service module"
  type        = string
  default     = ""
}

variable "secondary_origin_hostname" {
  description = "App Service default hostname for the secondary region. Empty string disables secondary origin"
  type        = string
  default     = ""
}

variable "secondary_origin_host_header" {
  description = "Host header sent to secondary origin"
  type        = string
  default     = ""
}

variable "secondary_private_link_id" {
  description = "Resource ID of private-link-enabled origin for secondary region"
  type        = string
  default     = ""
}

variable "custom_domain" {
  description = "Custom domain hostname for the application (e.g., app.contoso.com). Empty string uses Front Door default"
  type        = string
  default     = ""
}

# ---------------------------------------------------------------------------
# App Service
# ---------------------------------------------------------------------------
variable "app_service_sku" {
  description = "SKU for the App Service Plan"
  type        = string
  default     = "P1v3"

  validation {
    condition     = can(regex("^P[0-9]v3$", var.app_service_sku))
    error_message = "SKU must be a Premium v3 tier (e.g., P1v3, P2v3, P3v3)."
  }
}

variable "app_service_zone_balanced" {
  description = "Enable zone balancing for the App Service Plan"
  type        = bool
  default     = true
}

variable "app_service_min_instances" {
  description = "Minimum number of worker instances for the App Service Plan"
  type        = number
  default     = 3

  validation {
    condition     = var.app_service_min_instances >= 1
    error_message = "Minimum instance count must be at least 1."
  }
}

variable "dotnet_version" {
  description = ".NET runtime version for the Linux web app"
  type        = string
  default     = "8.0"
}

# ---------------------------------------------------------------------------
# Cosmos DB
# ---------------------------------------------------------------------------
variable "cosmos_consistency_level" {
  description = "Default consistency level for Cosmos DB"
  type        = string
  default     = "Session"

  validation {
    condition     = contains(["Strong", "BoundedStaleness", "Session", "ConsistentPrefix", "Eventual"], var.cosmos_consistency_level)
    error_message = "Consistency level must be one of: Strong, BoundedStaleness, Session, ConsistentPrefix, Eventual."
  }
}

variable "cosmos_database_name" {
  description = "Name of the Cosmos DB SQL database"
  type        = string
  default     = "refarchdb"
}

variable "cosmos_autoscale_max_throughput" {
  description = "Maximum autoscale throughput (RU/s) for Cosmos DB containers"
  type        = number
  default     = 4000
}

# ---------------------------------------------------------------------------
# Redis Cache
# ---------------------------------------------------------------------------
variable "redis_sku" {
  description = "SKU for Azure Cache for Redis"
  type        = string
  default     = "Standard"

  validation {
    condition     = contains(["Basic", "Standard", "Premium"], var.redis_sku)
    error_message = "Redis SKU must be Basic, Standard, or Premium."
  }
}

variable "redis_family" {
  description = "Family for Redis Cache (C = Basic/Standard, P = Premium)"
  type        = string
  default     = "C"

  validation {
    condition     = contains(["C", "P"], var.redis_family)
    error_message = "Redis family must be C (Basic/Standard) or P (Premium)."
  }
}

variable "redis_capacity" {
  description = "Capacity (size) for Redis Cache"
  type        = number
  default     = 2

  validation {
    condition     = var.redis_capacity >= 0 && var.redis_capacity <= 6
    error_message = "Redis capacity must be between 0 and 6."
  }
}

variable "redis_eviction_policy" {
  description = "Redis eviction policy"
  type        = string
  default     = "allkeys-lru"

  validation {
    condition     = contains(["allkeys-lru", "allkeys-random", "allkeys-lfu", "volatile-lru", "volatile-random", "volatile-lfu", "volatile-ttl", "noeviction"], var.redis_eviction_policy)
    error_message = "Invalid Redis eviction policy."
  }
}

# ---------------------------------------------------------------------------
# WAF and health probes
# ---------------------------------------------------------------------------
variable "waf_mode" {
  description = "WAF policy mode: Prevention or Detection"
  type        = string
  default     = "Prevention"

  validation {
    condition     = contains(["Prevention", "Detection"], var.waf_mode)
    error_message = "WAF mode must be Prevention or Detection."
  }
}

variable "rate_limit_threshold" {
  description = "Max requests per client IP within the rate limit window"
  type        = number
  default     = 300
}

variable "health_probe_path" {
  description = "Path used by Front Door health probes"
  type        = string
  default     = "/health/ready"
}

variable "health_probe_interval_seconds" {
  description = "Interval between health probes in seconds"
  type        = number
  default     = 30
}

variable "additional_latency_ms" {
  description = "Additional latency in ms for load balancing decisions"
  type        = number
  default     = 50
}

variable "load_balancing_sample_size" {
  description = "Number of samples for load balancing"
  type        = number
  default     = 4
}

variable "load_balancing_successful_samples" {
  description = "Number of successful samples required for health"
  type        = number
  default     = 2
}

# ---------------------------------------------------------------------------
# Security
# ---------------------------------------------------------------------------
variable "blocked_country_codes" {
  description = "Country codes to geo-block via WAF"
  type        = list(string)
  default     = []
}

# ---------------------------------------------------------------------------
# Service Bus
# ---------------------------------------------------------------------------
variable "service_bus_capacity" {
  description = "Capacity (messaging units) for Service Bus Premium"
  type        = number
  default     = 1

  validation {
    condition     = contains([1, 2, 4, 8, 16], var.service_bus_capacity)
    error_message = "Service Bus Premium capacity must be 1, 2, 4, 8, or 16 messaging units."
  }
}

variable "service_bus_max_delivery_count" {
  description = "Maximum delivery count before dead-lettering for Service Bus queues"
  type        = number
  default     = 10
}

# ---------------------------------------------------------------------------
# Dead-Letter Processor
# ---------------------------------------------------------------------------
variable "dlq_alert_severity" {
  description = "Severity level for dead-letter queue monitoring alerts"
  type        = number
  default     = 2

  validation {
    condition     = contains([0, 1, 2, 3, 4], var.dlq_alert_severity)
    error_message = "Alert severity must be between 0 (Critical) and 4 (Verbose)."
  }
}

variable "dlq_blob_count_threshold" {
  description = "Threshold for dead-letter blob count metric alert"
  type        = number
  default     = 100
}