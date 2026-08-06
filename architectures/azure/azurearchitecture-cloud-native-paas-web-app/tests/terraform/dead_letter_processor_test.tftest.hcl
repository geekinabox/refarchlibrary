provider "azurerm" {
  features {
    key_vault {
      purge_soft_delete_on_destroy    = false
      recover_soft_deleted_key_vaults = true
    }
  }
}

provider "random" {
}

run "validate_dead_letter_processor_variables" {
  command = plan

  variables {
    name_prefix               = "tftest-refarch-dev-eastus"
    resource_group_name       = "tftest-rg-regional"
    location                  = "eastus"
    tags = {
      Project     = "refarch"
      Environment = "test"
      ManagedBy   = "terraform"
    }
    service_bus_namespace_id  = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/tftest-rg/providers/Microsoft.ServiceBus/namespaces/tftest-sbns"
    alert_severity            = 2
    dlq_blob_count_threshold  = 100
  }

  assert {
    condition     = can(module.dead_letter_processor.dlq_storage_account_id)
    error_message = "dlq_storage_account_id output is not defined"
  }

  assert {
    condition     = can(module.dead_letter_processor.dlq_storage_account_name)
    error_message = "dlq_storage_account_name output is not defined"
  }

  assert {
    condition     = can(module.dead_letter_processor.event_grid_dead_letter_container_id)
    error_message = "event_grid_dead_letter_container_id output is not defined"
  }

  assert {
    condition     = can(module.dead_letter_processor.service_bus_dead_letter_container_name)
    error_message = "service_bus_dead_letter_container_name output is not defined"
  }

  assert {
    condition     = can(module.dead_letter_processor.outbox_dead_letter_container_name)
    error_message = "outbox_dead_letter_container_name output is not defined"
  }
}

run "validate_dlq_alerts" {
  command = plan

  variables {
    name_prefix               = "tftest-refarch-dev-eastus"
    resource_group_name       = "tftest-rg-regional"
    location                  = "eastus"
    service_bus_namespace_id  = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/tftest-rg/providers/Microsoft.ServiceBus/namespaces/tftest-sbns"
    alert_severity            = 1
    dlq_blob_count_threshold  = 50
  }

  assert {
    condition     = can(module.dead_letter_processor.dlq_metric_alert_id)
    error_message = "dlq_metric_alert_id output is not defined"
  }
}

run "validate_alert_severity_constraint" {
  command = plan

  variables {
    name_prefix               = "tftest-refarch-dev-eastus"
    resource_group_name       = "tftest-rg-regional"
    location                  = "eastus"
    service_bus_namespace_id  = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/tftest-rg/providers/Microsoft.ServiceBus/namespaces/tftest-sbns"
    alert_severity            = 5
  }

  expect_failures = [
    var.alert_severity,
  ]
}