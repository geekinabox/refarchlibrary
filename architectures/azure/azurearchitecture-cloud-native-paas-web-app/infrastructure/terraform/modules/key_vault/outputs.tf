output "key_vault_id" {
  description = "ID of the Key Vault"
  value       = azurerm_key_vault.this.id
}

output "key_vault_uri" {
  description = "URI of the Key Vault"
  value       = azurerm_key_vault.this.vault_uri
}

output "key_vault_name" {
  description = "Name of the Key Vault"
  value       = azurerm_key_vault.this.name
}

output "redis_connection_string_secret_id" {
  description = "Key Vault secret ID for the Redis connection string"
  value       = azurerm_key_vault_secret.redis_connection_string.id
}

output "cosmos_endpoint_secret_id" {
  description = "Key Vault secret ID for the Cosmos DB endpoint"
  value       = azurerm_key_vault_secret.cosmos_endpoint.id
}

output "cosmos_database_name_secret_id" {
  description = "Key Vault secret ID for the Cosmos DB database name"
  value       = azurerm_key_vault_secret.cosmos_database_name.id
}

output "service_bus_connection_string_secret_id" {
  description = "Key Vault secret ID for the Service Bus connection string"
  value       = try(azurerm_key_vault_secret.service_bus_connection_string[0].id, null)
}

output "private_endpoint_id" {
  description = "ID of the private endpoint, if created"
  value       = try(azurerm_private_endpoint.key_vault[0].id, null)
}