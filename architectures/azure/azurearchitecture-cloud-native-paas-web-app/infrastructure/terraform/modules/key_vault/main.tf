resource "random_string" "suffix" {
  length  = 5
  special = false
  upper   = false
}

resource "azurerm_key_vault" "this" {
  name                = "${var.name_prefix}-kv-${random_string.suffix.result}"
  resource_group_name = var.resource_group_name
  location            = var.location
  tenant_id           = data.azurerm_client_config.current.tenant_id
  sku_name            = "standard"
  tags                = var.tags

  soft_delete_retention_days = var.soft_delete_retention_days
  purge_protection_enabled   = var.purge_protection_enabled

  public_network_access_enabled = var.private_endpoint_subnet_id == null ? true : false

  network_acls {
    default_action = var.private_endpoint_subnet_id != null ? "Deny" : "Allow"
    bypass         = "AzureServices"
  }
}

data "azurerm_client_config" "current" {}

resource "azurerm_key_vault_secret" "redis_connection_string" {
  name         = "redis-connection-string"
  value        = var.redis_connection_string
  key_vault_id = azurerm_key_vault.this.id
  tags         = var.tags
}

resource "azurerm_key_vault_secret" "cosmos_endpoint" {
  name         = "cosmos-endpoint"
  value        = var.cosmos_endpoint
  key_vault_id = azurerm_key_vault.this.id
  tags         = var.tags
}

resource "azurerm_key_vault_secret" "cosmos_database_name" {
  name         = "cosmos-database-name"
  value        = var.cosmos_database_name
  key_vault_id = azurerm_key_vault.this.id
  tags         = var.tags
}

resource "azurerm_key_vault_secret" "service_bus_connection_string" {
  count        = var.service_bus_connection_string != "" ? 1 : 0
  name         = "service-bus-connection-string"
  value        = var.service_bus_connection_string
  key_vault_id = azurerm_key_vault.this.id
  tags         = var.tags
}

resource "azurerm_role_assignment" "current_user" {
  scope                = azurerm_key_vault.this.id
  role_definition_name = "Key Vault Administrator"
  principal_id         = data.azurerm_client_config.current.object_id
}

resource "azurerm_private_endpoint" "key_vault" {
  count               = var.private_endpoint_subnet_id != null ? 1 : 0
  name                = "${var.name_prefix}-kv-pe"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.private_endpoint_subnet_id
  tags                = var.tags

  private_service_connection {
    name                           = "${var.name_prefix}-kv-psc"
    private_connection_resource_id = azurerm_key_vault.this.id
    subresource_names              = ["vault"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "${var.name_prefix}-kv-pdzg"
    private_dns_zone_ids = var.private_dns_zone_ids
  }
}