provider "azurerm" {
  features {
    key_vault {
      purge_soft_delete_on_destroy    = false
      recover_soft_deleted_key_vaults = true
    }
  }
}

run "validate_event_grid_variables" {
  command = plan

  variables {
    name_prefix         = "tftest-refarch-dev"
    resource_group_name = "tftest-rg-regional"
    tags = {
      Project     = "refarch"
      Environment = "test"
      ManagedBy   = "terraform"
    }
    source_resource_id   = "/subscriptions/test/resourceGroups/tftest-rg-regional"
    service_bus_queue_id = "/subscriptions/test/resourceGroups/tftest-rg-regional/providers/Microsoft.ServiceBus/namespaces/tftest-sbns/queues/domain-events"
    max_delivery_attempts = 10
    event_ttl             = 1440
  }

  assert {
    condition     = can(module.event_grid.system_topic_id)
    error_message = "system_topic_id output is not defined"
  }

  assert {
    condition     = can(module.event_grid.system_topic_endpoint)
    error_message = "system_topic_endpoint output is not defined"
  }
}

run "validate_system_topic_name" {
  command = plan

  variables {
    name_prefix         = "tftest-refarch-dev"
    resource_group_name = "tftest-rg-regional"
    source_resource_id   = "/subscriptions/test/resourceGroups/tftest-rg-regional"
    service_bus_queue_id = "/subscriptions/test/resourceGroups/tftest-rg-regional/providers/Microsoft.ServiceBus/namespaces/tftest-sbns/queues/domain-events"
  }

  assert {
    condition     = can(module.event_grid.system_topic_name)
    error_message = "system_topic_name output is not defined"
  }
}