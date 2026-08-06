output "cosmos_account_id" {
  description = "ID of the Cosmos DB account"
  value       = azurerm_cosmosdb_account.this.id
}

output "cosmos_account_endpoint" {
  description = "Endpoint URI of the Cosmos DB account"
  value       = azurerm_cosmosdb_account.this.endpoint
}

output "cosmos_account_key" {
  description = "Primary key of the Cosmos DB account"
  value       = azurerm_cosmosdb_account.this.primary_key
  sensitive   = true
}

output "cosmos_account_connection_strings" {
  description = "Connection strings for the Cosmos DB account"
  value       = [azurerm_cosmosdb_account.this.primary_sql_connection_string]
  sensitive   = true
}

output "database_id" {
  description = "ID of the Cosmos DB SQL database"
  value       = azurerm_cosmosdb_sql_database.this.id
}

output "database_name" {
  description = "Name of the Cosmos DB SQL database"
  value       = azurerm_cosmosdb_sql_database.this.name
}

output "container_ids" {
  description = "Map of container names to container IDs"
  value       = { for k, c in azurerm_cosmosdb_sql_container.containers : k => c.id }
}

output "container_names" {
  description = "Map of container names"
  value       = { for k, c in azurerm_cosmosdb_sql_container.containers : k => c.name }
}

output "read_endpoints" {
  description = "List of read endpoints for the Cosmos DB account"
  value       = azurerm_cosmosdb_account.this.read_endpoints
}

output "write_endpoints" {
  description = "List of write endpoints for the Cosmos DB account"
  value       = azurerm_cosmosdb_account.this.write_endpoints
}

output "private_endpoint_id" {
  description = "ID of the private endpoint, if created"
  value       = try(azurerm_private_endpoint.cosmos_db[0].id, null)
}