output "resource_group_name" {
  description = "Name of the global resource group"
  value       = azurerm_resource_group.this.name
}

output "regional_resource_group_name" {
  description = "Name of the regional resource group"
  value       = azurerm_resource_group.regional.name
}

output "front_door_endpoint_hostname" {
  description = "Front Door endpoint default hostname"
  value       = module.front_door.front_door_endpoint_hostname
}

output "front_door_profile_id" {
  description = "ID of the Front Door Premium profile"
  value       = module.front_door.front_door_profile_id
}

output "waf_policy_id" {
  description = "ID of the WAF policy"
  value       = module.front_door.waf_policy_id
}

output "dns_zone_name_servers" {
  description = "Name servers for the DNS zone"
  value       = module.dns_zones.dns_zone_name_servers
}

output "dns_zone_id" {
  description = "ID of the DNS zone"
  value       = module.dns_zones.dns_zone_id
}

# --- Phase 2 outputs ---
output "app_service_hostname" {
  description = "Default hostname of the primary App Service"
  value       = module.app_service.app_service_default_hostname
}

output "app_service_id" {
  description = "ID of the primary App Service"
  value       = module.app_service.app_service_id
}

output "app_service_plan_id" {
  description = "ID of the App Service Plan"
  value       = module.app_service.service_plan_id
}

output "staging_slot_hostname" {
  description = "Default hostname of the staging deployment slot"
  value       = module.app_service.staging_slot_default_hostname
}

output "managed_identity_principal_id" {
  description = "Principal ID of the user-assigned managed identity"
  value       = module.app_service.managed_identity_principal_id
}

output "cosmos_account_endpoint" {
  description = "Endpoint URI of the Cosmos DB account"
  value       = module.cosmos.cosmos_account_endpoint
}

output "cosmos_database_name" {
  description = "Name of the Cosmos DB database"
  value       = module.cosmos.database_name
}

output "cosmos_container_names" {
  description = "Map of Cosmos DB container names"
  value       = module.cosmos.container_names
}

output "cosmos_read_endpoints" {
  description = "List of Cosmos DB read endpoints"
  value       = module.cosmos.read_endpoints
}

output "cosmos_write_endpoints" {
  description = "List of Cosmos DB write endpoints"
  value       = module.cosmos.write_endpoints
}

output "redis_cache_hostname" {
  description = "Hostname of the Redis Cache"
  value       = module.redis_cache.redis_cache_hostname
}

output "redis_cache_ssl_port" {
  description = "SSL port of the Redis Cache"
  value       = module.redis_cache.redis_cache_ssl_port
}

output "vnet_id" {
  description = "ID of the regional VNet"
  value       = azurerm_virtual_network.this.id
}

output "vnet_integration_subnet_id" {
  description = "ID of the App Service VNet integration subnet"
  value       = azurerm_subnet.vnet_integration.id
}

output "private_endpoint_subnet_id" {
  description = "ID of the private endpoint subnet"
  value       = azurerm_subnet.private_endpoints.id
}

# --- Phase 3 outputs ---
output "service_bus_namespace_id" {
  description = "ID of the Service Bus namespace"
  value       = module.service_bus.service_bus_namespace_id
}

output "service_bus_domain_events_queue" {
  description = "Name of the domain events queue"
  value       = module.service_bus.domain_events_queue_name
}

output "service_bus_outbox_queue" {
  description = "Name of the outbox queue"
  value       = module.service_bus.outbox_queue_name
}

output "event_grid_system_topic_id" {
  description = "ID of the Event Grid system topic"
  value       = module.event_grid.system_topic_id
}

output "key_vault_id" {
  description = "ID of the Key Vault"
  value       = module.key_vault.key_vault_id
}

output "key_vault_uri" {
  description = "URI of the Key Vault"
  value       = module.key_vault.key_vault_uri
}

# --- Phase 5 outputs ---
output "dlq_storage_account_id" {
  description = "ID of the dead-letter storage account"
  value       = module.dead_letter_processor.dlq_storage_account_id
}

output "dlq_storage_account_name" {
  description = "Name of the dead-letter storage account"
  value       = module.dead_letter_processor.dlq_storage_account_name
}

output "event_grid_dead_letter_container_id" {
  description = "ARM ID of the Event Grid dead-letter storage container"
  value       = module.dead_letter_processor.event_grid_dead_letter_container_id
}

output "dlq_metric_alert_id" {
  description = "ID of the DLQ depth metric alert"
  value       = module.dead_letter_processor.dlq_metric_alert_id
}