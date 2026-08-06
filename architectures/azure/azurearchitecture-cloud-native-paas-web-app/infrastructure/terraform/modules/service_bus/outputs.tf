output "service_bus_namespace_id" {
  description = "ID of the Service Bus namespace"
  value       = azurerm_servicebus_namespace.this.id
}

output "service_bus_namespace_endpoint" {
  description = "Endpoint of the Service Bus namespace"
  value       = "Endpoint=sb://${azurerm_servicebus_namespace.this.name}.servicebus.windows.net/;SharedAccessKeyName=RootManageSharedAccessKey;SharedAccessKey=${azurerm_servicebus_namespace.this.default_primary_key}"
  sensitive   = true
}

output "service_bus_namespace_fqdn" {
  description = "Fully qualified domain name of the Service Bus namespace"
  value       = "${azurerm_servicebus_namespace.this.name}.servicebus.windows.net"
}

output "domain_events_queue_id" {
  description = "ID of the domain events queue"
  value       = azurerm_servicebus_queue.domain_events.id
}

output "domain_events_queue_name" {
  description = "Name of the domain events queue"
  value       = azurerm_servicebus_queue.domain_events.name
}

output "outbox_queue_id" {
  description = "ID of the outbox queue"
  value       = azurerm_servicebus_queue.outbox.id
}

output "outbox_queue_name" {
  description = "Name of the outbox queue"
  value       = azurerm_servicebus_queue.outbox.name
}

output "domain_events_topic_id" {
  description = "ID of the domain events topic"
  value       = azurerm_servicebus_topic.domain_events.id
}

output "domain_events_topic_name" {
  description = "Name of the domain events topic"
  value       = azurerm_servicebus_topic.domain_events.name
}

output "namespace_identity_principal_id" {
  description = "Principal ID of the Service Bus namespace managed identity"
  value       = azurerm_servicebus_namespace.this.identity[0].principal_id
}

output "private_endpoint_id" {
  description = "ID of the private endpoint, if created"
  value       = try(azurerm_private_endpoint.service_bus[0].id, null)
}