output "redis_cache_id" {
  description = "ID of the Redis Cache"
  value       = azurerm_redis_cache.this.id
}

output "redis_cache_hostname" {
  description = "Hostname of the Redis Cache"
  value       = azurerm_redis_cache.this.hostname
}

output "redis_cache_ssl_port" {
  description = "SSL port of the Redis Cache"
  value       = azurerm_redis_cache.this.ssl_port
}

output "redis_cache_port" {
  description = "Non-SSL port of the Redis Cache"
  value       = azurerm_redis_cache.this.port
}

output "redis_cache_primary_key" {
  description = "Primary access key of the Redis Cache"
  value       = azurerm_redis_cache.this.primary_access_key
  sensitive   = true
}

output "redis_cache_connection_string" {
  description = "Connection string for the Redis Cache (SSL)"
  value       = "${azurerm_redis_cache.this.hostname}:${azurerm_redis_cache.this.ssl_port},password=${azurerm_redis_cache.this.primary_access_key},ssl=True,abortConnect=False"
  sensitive   = true
}

output "private_endpoint_id" {
  description = "ID of the private endpoint, if created"
  value       = try(azurerm_private_endpoint.redis[0].id, null)
}