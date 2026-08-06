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

run "validate_service_bus_variables" {
  command = plan

  variables {
    name_prefix          = "tftest-refarch-dev-eastus"
    resource_group_name  = "tftest-rg-regional"
    location             = "eastus"
    tags = {
      Project     = "refarch"
      Environment = "test"
      ManagedBy   = "terraform"
    }
    capacity = 1
  }

  assert {
    condition     = can(module.service_bus.service_bus_namespace_id)
    error_message = "service_bus_namespace_id output is not defined"
  }

  assert {
    condition     = can(module.service_bus.domain_events_queue_id)
    error_message = "domain_events_queue_id output is not defined"
  }

  assert {
    condition     = can(module.service_bus.outbox_queue_id)
    error_message = "outbox_queue_id output is not defined"
  }

  assert {
    condition     = can(module.service_bus.domain_events_topic_id)
    error_message = "domain_events_topic_id output is not defined"
  }
}

run "validate_domain_events_topic" {
  command = plan

  variables {
    name_prefix          = "tftest-refarch-dev-eastus"
    resource_group_name  = "tftest-rg-regional"
    location             = "eastus"
    capacity = 1
  }

  assert {
    condition     = can(module.service_bus.domain_events_topic_name)
    error_message = "domain_events_topic_name output is not defined"
  }

  assert {
    condition     = can(module.service_bus.namespace_identity_principal_id)
    error_message = "namespace_identity_principal_id output is not defined"
  }
}

run "validate_premium_capacity" {
  command = plan

  variables {
    name_prefix          = "tftest-refarch-dev-eastus"
    resource_group_name  = "tftest-rg-regional"
    location             = "eastus"
    capacity = 2
  }

  assert {
    condition     = contains([1, 2, 4, 8, 16], var.capacity)
    error_message = "Premium capacity must be 1, 2, 4, 8, or 16 messaging units."
  }
}

run "validate_invalid_capacity_expects_failure" {
  command = plan

  variables {
    name_prefix          = "tftest-refarch-dev-eastus"
    resource_group_name  = "tftest-rg-regional"
    location             = "eastus"
    capacity             = 3
  }

  expect_failures = [
    var.capacity,
  ]
}