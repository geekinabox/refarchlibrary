resource "azurerm_eventgrid_system_topic" "domain_events" {
  name                = "${var.name_prefix}-eg-domain-events"
  resource_group_name = var.resource_group_name
  location            = "global"
  source_arm_resource_id = var.source_resource_id
  topic_type          = var.topic_type
  tags                = var.tags
}

resource "azurerm_eventgrid_system_topic_event_subscription" "service_bus" {
  name                = "${var.name_prefix}-eg-sb-sub"
  system_topic        = azurerm_eventgrid_system_topic.domain_events.name
  resource_group_name = var.resource_group_name

  service_bus_queue_endpoint_id = var.service_bus_queue_id

  retry_policy {
    max_delivery_attempts = var.max_delivery_attempts
    event_time_to_live    = var.event_ttl
  }

  dead_letter_storage_blob_container_arm_id = var.dead_letter_container_id

  delivery_property_mapping {
    name    = "specversion"
    type    = "Static"
    value   = "1.0"
    header  = true
    secret  = false
  }

  delivery_property_mapping {
    name    = "source"
    type    = "Static"
    value   = "/domain/events"
    header  = true
    secret  = false
  }

  delivery_identity {
    type                   = "SystemAssigned"
  }

  depends_on = [azurerm_eventgrid_system_topic.domain_events]
}

resource "azurerm_eventgrid_system_topic_event_subscription" "blob_dead_letter" {
  count               = var.dead_letter_container_id != null ? 1 : 0
  name                = "${var.name_prefix}-eg-dlq-sub"
  system_topic        = azurerm_eventgrid_system_topic.domain_events.name
  resource_group_name = var.resource_group_name

  eventhub_endpoint_id = var.eventhub_endpoint_id

  retry_policy {
    max_delivery_attempts = var.max_delivery_attempts
    event_time_to_live    = var.event_ttl
  }
}