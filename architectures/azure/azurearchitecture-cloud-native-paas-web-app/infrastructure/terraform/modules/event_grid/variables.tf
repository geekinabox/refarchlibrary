variable "name_prefix" {
  description = "Prefix applied to Event Grid resource names"
  type        = string
}

variable "resource_group_name" {
  description = "Resource group for Event Grid resources"
  type        = string
}

variable "tags" {
  description = "Tags applied to all resources"
  type        = map(string)
  default     = {}
}

variable "source_resource_id" {
  description = "ARM ID of the resource that publishes events (e.g., Cosmos DB account or App Service)"
  type        = string
}

variable "topic_type" {
  description = "Topic type for the system topic (e.g., Microsoft.DocumentDb.databaseAccounts)"
  type        = string
  default     = "Microsoft.Resources.ResourceGroups"
}

variable "service_bus_queue_id" {
  description = "ID of the Service Bus queue to forward events to"
  type        = string
  default     = null
}

variable "eventhub_endpoint_id" {
  description = "ID of the Event Hub for dead-letter event forwarding"
  type        = string
  default     = null
}

variable "dead_letter_container_id" {
  description = "ARM ID of the dead-letter storage container"
  type        = string
  default     = null
}

variable "max_delivery_attempts" {
  description = "Maximum delivery attempts before dead-lettering"
  type        = number
  default     = 10
}

variable "event_ttl" {
  description = "Event time-to-live in minutes"
  type        = number
  default     = 1440
}