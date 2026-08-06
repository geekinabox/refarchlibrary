resource "azurerm_service_plan" "this" {
  name                   = "${var.name_prefix}-asp"
  resource_group_name    = var.resource_group_name
  location               = var.location
  os_type                = "Linux"
  sku_name               = var.sku_name
  zone_balancing_enabled = var.zone_balancing_enabled
  worker_count           = var.minimum_instance_count
  tags                   = var.tags
}

resource "azurerm_linux_web_app" "this" {
  name                = "${var.name_prefix}-app"
  resource_group_name = var.resource_group_name
  location            = var.location
  service_plan_id     = azurerm_service_plan.this.id
  https_only          = true
  tags                = var.tags

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.this.id]
  }

  site_config {
    always_on              = var.always_on
    health_check_path      = var.health_check_path
    http2_enabled          = true
    minimum_tls_version    = "1.2"
    vnet_route_all_enabled = var.vnet_integration_subnet_id != null
    application_stack {
      dotnet_version = var.dotnet_version
    }
  }

  app_settings = merge(
    {
      "CosmosDb__Endpoint"     = var.cosmos_endpoint
      "CosmosDb__DatabaseName" = var.cosmos_database_name
      "ServiceBus__Namespace"  = var.service_bus_namespace
    },
    var.app_settings,
  )

  key_vault_reference_identity_id = var.key_vault_uri != null ? azurerm_user_assigned_identity.this.id : null

  connection_string {
    name  = "RedisConnection"
    type  = "Custom"
    value = var.key_vault_uri != null ? "@Microsoft.KeyVault(SecretUri=${var.key_vault_uri}secrets/redis-connection-string/)" : var.redis_connection_string
  }
}

resource "azurerm_linux_web_app_slot" "staging" {
  name           = "staging"
  app_service_id = azurerm_linux_web_app.this.id
  https_only     = true
  tags           = var.tags

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.this.id]
  }

  site_config {
    always_on              = var.always_on
    health_check_path      = var.health_check_path
    http2_enabled          = true
    minimum_tls_version    = "1.2"
    vnet_route_all_enabled = var.vnet_integration_subnet_id != null
    application_stack {
      dotnet_version = var.dotnet_version
    }
  }

  app_settings = merge(
    {
      "CosmosDb__Endpoint"     = var.cosmos_endpoint
      "CosmosDb__DatabaseName" = var.cosmos_database_name
      "ServiceBus__Namespace"  = var.service_bus_namespace
    },
    var.app_settings,
  )

  key_vault_reference_identity_id = var.key_vault_uri != null ? azurerm_user_assigned_identity.this.id : null

  connection_string {
    name  = "RedisConnection"
    type  = "Custom"
    value = var.key_vault_uri != null ? "@Microsoft.KeyVault(SecretUri=${var.key_vault_uri}secrets/redis-connection-string/)" : var.redis_connection_string
  }
}

resource "azurerm_user_assigned_identity" "this" {
  name                = "${var.name_prefix}-identity"
  resource_group_name = var.resource_group_name
  location            = var.location
  tags                = var.tags
}

resource "azurerm_role_assignment" "web_app_key_vault_secrets" {
  count                = var.key_vault_id != null ? 1 : 0
  scope                = var.key_vault_id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.this.principal_id
}

resource "azurerm_private_endpoint" "app_service" {
  count               = var.private_endpoint_subnet_id != null ? 1 : 0
  name                = "${var.name_prefix}-app-pe"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.private_endpoint_subnet_id
  tags                = var.tags

  private_service_connection {
    name                           = "${var.name_prefix}-app-psc"
    private_connection_resource_id = azurerm_linux_web_app.this.id
    subresource_names              = ["sites"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "${var.name_prefix}-app-pdzg"
    private_dns_zone_ids = var.private_dns_zone_ids
  }
}

resource "azurerm_app_service_virtual_network_swift_connection" "this" {
  count          = var.vnet_integration_subnet_id != null ? 1 : 0
  app_service_id = azurerm_linux_web_app.this.id
  subnet_id      = var.vnet_integration_subnet_id
}

resource "azurerm_app_service_virtual_network_swift_connection" "staging" {
  count          = var.vnet_integration_subnet_id != null ? 1 : 0
  app_service_id = azurerm_linux_web_app_slot.staging.id
  subnet_id      = var.vnet_integration_subnet_id
}

resource "random_string" "storage_suffix" {
  length  = 8
  special = false
  upper   = false
}

resource "azurerm_storage_account" "deployment" {
  name                     = "${replace(var.name_prefix, "-", "")}dep${random_string.storage_suffix.result}"
  resource_group_name      = var.resource_group_name
  location                 = var.location
  account_tier             = "Standard"
  account_replication_type = "LRS"
  tags                     = var.tags
}

resource "azurerm_storage_container" "deployment" {
  name                  = "deployment-packages"
  storage_account_name  = azurerm_storage_account.deployment.name
  container_access_type = "private"
}