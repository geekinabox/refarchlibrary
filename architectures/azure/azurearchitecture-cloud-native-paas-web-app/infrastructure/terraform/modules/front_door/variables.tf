variable "name_prefix" {
  description = "Prefix applied to all Front Door resource names"
  type        = string
}

variable "resource_group_name" {
  description = "Resource group for Front Door resources"
  type        = string
}

variable "tags" {
  description = "Tags applied to all resources"
  type        = map(string)
  default     = {}
}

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
  description = "Max requests per client IP within the rate limit duration"
  type        = number
  default     = 300
}

variable "rate_limit_duration_minutes" {
  description = "Rate limit duration in minutes"
  type        = number
  default     = 1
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
  description = "Additional latency in ms added to probe latency for load balancing"
  type        = number
  default     = 50
}

variable "load_balancing_sample_size" {
  description = "Number of samples used for load balancing decisions"
  type        = number
  default     = 4
}

variable "load_balancing_successful_samples" {
  description = "Number of successful samples required for origin to be considered healthy"
  type        = number
  default     = 2
}

variable "primary_location" {
  description = "Azure region for the primary origin"
  type        = string
}

variable "primary_origin_hostname" {
  description = "Hostname of the primary origin (App Service default hostname)"
  type        = string
}

variable "primary_origin_host_header" {
  description = "Host header sent to the primary origin. Defaults to origin hostname if empty"
  type        = string
  default     = ""
}

variable "primary_private_link_id" {
  description = "Resource ID of the private-link-enabled origin (App Service) for the primary region. Empty string disables private link"
  type        = string
  default     = ""
}

variable "secondary_location" {
  description = "Azure region for the secondary origin"
  type        = string
  default     = ""
}

variable "secondary_origin_hostname" {
  description = "Hostname of the secondary origin. Empty string disables secondary origin"
  type        = string
  default     = ""
}

variable "secondary_origin_host_header" {
  description = "Host header sent to the secondary origin"
  type        = string
  default     = ""
}

variable "secondary_private_link_id" {
  description = "Resource ID of the private-link-enabled origin (App Service) for the secondary region. Empty string disables private link"
  type        = string
  default     = ""
}

variable "custom_domain" {
  description = "Custom domain hostname (e.g., app.contoso.com). Empty string disables custom domain"
  type        = string
  default     = ""
}

variable "dns_zone_name" {
  description = "Azure DNS zone name for domain validation records"
  type        = string
  default     = ""
}

variable "blocked_country_codes" {
  description = "Country codes to block via WAF geo-filtering"
  type        = list(string)
  default     = []
}