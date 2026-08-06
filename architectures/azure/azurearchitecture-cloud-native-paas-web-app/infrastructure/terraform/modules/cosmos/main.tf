resource "random_string" "suffix" {
  length  = 5
  special = false
  upper   = false
}

resource "azurerm_cosmosdb_account" "this" {
  name                = "${var.name_prefix}-cosmos-${random_string.suffix.result}"
  resource_group_name = var.resource_group_name
  location            = var.primary_location
  offer_type          = "Standard"
  kind                = "GlobalDocumentDB"
  tags                = var.tags

  consistency_policy {
    consistency_level       = var.consistency_level
    max_interval_in_seconds = var.consistency_level == "Session" ? null : var.max_staleness_prefix_seconds
    max_staleness_prefix    = var.consistency_level == "Session" ? null : var.max_staleness_prefix_count
  }

  dynamic "geo_location" {
    for_each = var.locations
    content {
      location          = geo_location.value
      failover_priority = index(var.locations, geo_location.value)
    }
  }

  capabilities {
    name = "EnableServerless"
  }
}

resource "azurerm_cosmosdb_sql_database" "this" {
  name                = var.database_name
  resource_group_name = azurerm_cosmosdb_account.this.resource_group_name
  account_name        = azurerm_cosmosdb_account.this.name
}

resource "azurerm_cosmosdb_sql_container" "containers" {
  for_each = { for c in var.containers : c.name => c }

  name                  = each.value.name
  resource_group_name   = azurerm_cosmosdb_account.this.resource_group_name
  account_name          = azurerm_cosmosdb_account.this.name
  database_name         = azurerm_cosmosdb_sql_database.this.name
  partition_key_paths   = [each.value.partition_key_path]
  partition_key_version = each.value.partition_key_version

  autoscale_settings {
    max_throughput = each.value.autoscale_max_throughput
  }

  default_ttl = each.value.default_ttl
}

resource "azurerm_private_endpoint" "cosmos_db" {
  count               = var.private_endpoint_subnet_id != null ? 1 : 0
  name                = "${var.name_prefix}-cosmos-pe"
  location            = var.primary_location
  resource_group_name = var.resource_group_name
  subnet_id           = var.private_endpoint_subnet_id
  tags                = var.tags

  private_service_connection {
    name                           = "${var.name_prefix}-cosmos-psc"
    private_connection_resource_id = azurerm_cosmosdb_account.this.id
    subresource_names              = ["Sql"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "${var.name_prefix}-cosmos-pdzg"
    private_dns_zone_ids = var.private_dns_zone_ids
  }
}