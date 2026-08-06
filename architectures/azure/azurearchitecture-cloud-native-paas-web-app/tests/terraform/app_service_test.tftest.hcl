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

run "validate_app_service_variables" {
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
    sku_name               = "P1v3"
    zone_balancing_enabled = true
    minimum_instance_count = 3
    dotnet_version         = "8.0"
    health_check_path      = "/health/ready"
  }

  assert {
    condition     = can(module.app_service.service_plan_id)
    error_message = "service_plan_id output is not defined"
  }

  assert {
    condition     = can(module.app_service.app_service_id)
    error_message = "app_service_id output is not defined"
  }

  assert {
    condition     = can(module.app_service.app_service_default_hostname)
    error_message = "app_service_default_hostname output is not defined"
  }

  assert {
    condition     = can(module.app_service.managed_identity_principal_id)
    error_message = "managed_identity_principal_id output is not defined"
  }
}

run "validate_staging_slot_created" {
  command = plan

  variables {
    name_prefix          = "tftest-refarch-dev-eastus"
    resource_group_name  = "tftest-rg-regional"
    location             = "eastus"
    sku_name               = "P1v3"
    minimum_instance_count = 3
    dotnet_version         = "8.0"
  }

  assert {
    condition     = can(module.app_service.staging_slot_id)
    error_message = "staging_slot_id output is not defined"
  }

  assert {
    condition     = can(module.app_service.staging_slot_default_hostname)
    error_message = "staging_slot_default_hostname output is not defined"
  }
}

run "validate_app_service_sku_format" {
  command = plan

  variables {
    name_prefix          = "tftest-refarch-dev-eastus"
    resource_group_name  = "tftest-rg-regional"
    location             = "eastus"
    sku_name               = "P2v3"
    minimum_instance_count = 5
    dotnet_version         = "8.0"
  }

  assert {
    condition     = contains(["P1v3", "P2v3", "P3v3"], var.sku_name)
    error_message = "SKU name must be a valid Premium v3 tier"
  }
}

run "validate_deployment_storage" {
  command = plan

  variables {
    name_prefix          = "tftest-refarch-dev-eastus"
    resource_group_name  = "tftest-rg-regional"
    location             = "eastus"
    sku_name               = "P1v3"
    minimum_instance_count = 3
    dotnet_version         = "8.0"
  }

  assert {
    condition     = can(module.app_service.deployment_storage_account_name)
    error_message = "deployment_storage_account_name output is not defined"
  }

  assert {
    condition     = can(module.app_service.deployment_storage_container_name)
    error_message = "deployment_storage_container_name output is not defined"
  }
}