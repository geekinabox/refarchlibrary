variable "domain_name" {
  description = "DNS domain name (e.g., contoso.com)"
  type        = string
}

variable "resource_group_name" {
  description = "Resource group for DNS zone"
  type        = string
}

variable "tags" {
  description = "Tags applied to DNS zone"
  type        = map(string)
  default     = {}
}

variable "front_door_endpoint_hostname" {
  description = "Front Door endpoint hostname for CNAME/alias records. Empty string skips record creation"
  type        = string
  default     = ""
}

variable "front_door_endpoint_id" {
  description = "Front Door endpoint resource ID for alias records"
  type        = string
  default     = ""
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