output "system_topic_id" {
  description = "ID of the Event Grid system topic"
  value       = azurerm_eventgrid_system_topic.domain_events.id
}

output "system_topic_name" {
  description = "Name of the Event Grid system topic"
  value       = azurerm_eventgrid_system_topic.domain_events.name
}

output "system_topic_endpoint" {
  description = "Endpoint of the Event Grid system topic"
  value       = azurerm_eventgrid_system_topic.domain_events.endpoint
}