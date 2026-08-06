output "dlq_storage_account_id" {
  description = "ID of the dead-letter storage account"
  value       = azurerm_storage_account.dlq.id
}

output "dlq_storage_account_name" {
  description = "Name of the dead-letter storage account"
  value       = azurerm_storage_account.dlq.name
}

output "event_grid_dead_letter_container_id" {
  description = "ARM ID of the Event Grid dead-letter storage container"
  value       = azurerm_storage_container.event_grid_dead_letters.id
}

output "event_grid_dead_letter_container_name" {
  description = "Name of the Event Grid dead-letter storage container"
  value       = azurerm_storage_container.event_grid_dead_letters.name
}

output "service_bus_dead_letter_container_name" {
  description = "Name of the Service Bus dead-letter storage container"
  value       = azurerm_storage_container.service_bus_dead_letters.name
}

output "outbox_dead_letter_container_name" {
  description = "Name of the outbox dead-letter storage container"
  value       = azurerm_storage_container.outbox_dead_letters.name
}

output "dlq_metric_alert_id" {
  description = "ID of the DLQ depth metric alert"
  value       = azurerm_monitor_metric_alert.dlq_depth.id
}

output "private_endpoint_id" {
  description = "ID of the private endpoint, if created"
  value       = try(azurerm_private_endpoint.dlq_storage[0].id, null)
}