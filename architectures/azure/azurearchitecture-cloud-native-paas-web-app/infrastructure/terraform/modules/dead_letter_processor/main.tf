resource "azurerm_storage_account" "dlq" {
  name                     = "${replace(var.name_prefix, "-", "")}dlq${random_string.suffix.result}"
  resource_group_name      = var.resource_group_name
  location                 = var.location
  account_tier             = "Standard"
  account_replication_type = "LRS"
  tags                     = var.tags

  blob_properties {
    delete_retention_policy {
      days = 30
    }
    container_delete_retention_policy {
      days = 30
    }
  }
}

resource "random_string" "suffix" {
  length  = 5
  special = false
  upper   = false
}

resource "azurerm_storage_container" "event_grid_dead_letters" {
  name                  = "dead-letter-events"
  storage_account_name  = azurerm_storage_account.dlq.name
  container_access_type = "private"
}

resource "azurerm_storage_container" "service_bus_dead_letters" {
  name                  = "dead-letter-servicebus"
  storage_account_name  = azurerm_storage_account.dlq.name
  container_access_type = "private"
}

resource "azurerm_storage_container" "outbox_dead_letters" {
  name                  = "dead-letter-outbox"
  storage_account_name  = azurerm_storage_account.dlq.name
  container_access_type = "private"
}

resource "azurerm_monitor_metric_alert" "dlq_depth" {
  name                = "${var.name_prefix}-ma-dlq-depth"
  resource_group_name = var.resource_group_name
  scopes              = [azurerm_storage_account.dlq.id]
  description         = "Alert when dead-letter storage blob count exceeds threshold"
  severity            = var.alert_severity
  frequency           = "PT5M"
  window_size         = "PT15M"

  criteria {
    metric_namespace = "Microsoft.Storage/storageAccounts"
    metric_name      = "BlobCount"
    aggregation      = "Average"
    operator         = "GreaterThan"
    threshold        = var.dlq_blob_count_threshold
  }

  action {
    action_group_id = var.action_group_id
  }

  tags = var.tags
}

resource "azurerm_role_assignment" "mi_dlq_storage_blob_contributor" {
  count                = var.managed_identity_principal_id != null ? 1 : 0
  scope                = azurerm_storage_account.dlq.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = var.managed_identity_principal_id
}

resource "azurerm_private_endpoint" "dlq_storage" {
  count               = var.private_endpoint_subnet_id != null ? 1 : 0
  name                = "${var.name_prefix}-dlq-pe"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.private_endpoint_subnet_id
  tags                = var.tags

  private_service_connection {
    name                           = "${var.name_prefix}-dlq-psc"
    private_connection_resource_id = azurerm_storage_account.dlq.id
    subresource_names              = ["blob"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "${var.name_prefix}-dlq-pdzg"
    private_dns_zone_ids = var.private_dns_zone_ids
  }
}