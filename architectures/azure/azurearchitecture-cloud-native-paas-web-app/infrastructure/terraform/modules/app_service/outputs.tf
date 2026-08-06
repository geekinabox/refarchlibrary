output "service_plan_id" {
  description = "ID of the App Service Plan"
  value       = azurerm_service_plan.this.id
}

output "app_service_id" {
  description = "ID of the Linux Web App"
  value       = azurerm_linux_web_app.this.id
}

output "app_service_default_hostname" {
  description = "Default hostname of the Linux Web App"
  value       = azurerm_linux_web_app.this.default_hostname
}

output "staging_slot_id" {
  description = "ID of the staging deployment slot"
  value       = azurerm_linux_web_app_slot.staging.id
}

output "staging_slot_default_hostname" {
  description = "Default hostname of the staging slot"
  value       = azurerm_linux_web_app_slot.staging.default_hostname
}

output "managed_identity_id" {
  description = "ID of the user-assigned managed identity"
  value       = azurerm_user_assigned_identity.this.id
}

output "managed_identity_principal_id" {
  description = "Principal ID of the user-assigned managed identity"
  value       = azurerm_user_assigned_identity.this.principal_id
}

output "managed_identity_client_id" {
  description = "Client ID of the user-assigned managed identity"
  value       = azurerm_user_assigned_identity.this.client_id
}

output "private_endpoint_id" {
  description = "ID of the private endpoint, if created"
  value       = try(azurerm_private_endpoint.app_service[0].id, null)
}

output "private_endpoint_private_ip" {
  description = "Private IP address of the App Service private endpoint, if created"
  value       = try(azurerm_private_endpoint.app_service[0].private_service_connection[0].private_ip_address, null)
}

output "deployment_storage_account_name" {
  description = "Storage account name for deployment package uploads"
  value       = azurerm_storage_account.deployment.name
}

output "deployment_storage_container_name" {
  description = "Storage container name for deployment packages"
  value       = azurerm_storage_container.deployment.name
}