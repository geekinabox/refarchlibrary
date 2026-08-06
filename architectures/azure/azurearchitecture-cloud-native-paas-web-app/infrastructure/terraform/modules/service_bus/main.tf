resource "azurerm_servicebus_namespace" "this" {
  name                = "${var.name_prefix}-sbns"
  resource_group_name = var.resource_group_name
  location            = var.location
  sku                 = "Premium"
  capacity            = var.capacity
  tags                = var.tags

  identity {
    type = "SystemAssigned"
  }
}

resource "azurerm_servicebus_queue" "domain_events" {
  name                                 = "domain-events"
  namespace_id                         = azurerm_servicebus_namespace.this.id
  lock_duration                        = "PT30S"
  max_delivery_count                   = var.max_delivery_count
  dead_lettering_on_message_expiration = true

  requires_duplicate_detection            = true
  duplicate_detection_history_time_window = "PT30S"

  default_message_ttl = var.message_ttl
}

resource "azurerm_servicebus_queue" "outbox" {
  name                                 = "outbox"
  namespace_id                         = azurerm_servicebus_namespace.this.id
  lock_duration                        = "PT30S"
  max_delivery_count                   = 5
  dead_lettering_on_message_expiration = true

  requires_duplicate_detection            = true
  duplicate_detection_history_time_window = "PT30S"

  default_message_ttl = "P1D"
}

resource "azurerm_servicebus_topic" "domain_events" {
  name         = "domain-events"
  namespace_id = azurerm_servicebus_namespace.this.id

  requires_duplicate_detection            = true
  duplicate_detection_history_time_window = "PT30S"

  default_message_ttl = var.message_ttl
}

resource "azurerm_servicebus_subscription" "integration_handlers" {
  name                                 = "integration-handlers"
  topic_id                             = azurerm_servicebus_topic.domain_events.id
  max_delivery_count                   = var.max_delivery_count
  dead_lettering_on_message_expiration = true

  default_message_ttl = var.message_ttl
}

resource "azurerm_private_endpoint" "service_bus" {
  count               = var.private_endpoint_subnet_id != null ? 1 : 0
  name                = "${var.name_prefix}-sbns-pe"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.private_endpoint_subnet_id
  tags                = var.tags

  private_service_connection {
    name                           = "${var.name_prefix}-sbns-psc"
    private_connection_resource_id = azurerm_servicebus_namespace.this.id
    subresource_names              = ["namespace"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "${var.name_prefix}-sbns-pdzg"
    private_dns_zone_ids = var.private_dns_zone_ids
  }
}