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

run "validate_key_vault_variables" {
  command = plan

  variables {
    name_prefix          = "tftest-refarch-dev"
    resource_group_name  = "tftest-rg-regional"
    location             = "eastus"
    tags = {
      Project     = "refarch"
      Environment = "test"
      ManagedBy   = "terraform"
    }
    redis_connection_string = "tftest-redis:6380,password=test,ssl=True"
    cosmos_endpoint         = "https://tftest-cosmos.documents.azure.com:443/"
    cosmos_database_name    = "tftestdb"
    service_bus_connection_string = "Endpoint=sb://tftest.servicebus.windows.net/"
  }

  assert {
    condition     = can(module.key_vault.key_vault_id)
    error_message = "key_vault_id output is not defined"
  }

  assert {
    condition     = can(module.key_vault.key_vault_uri)
    error_message = "key_vault_uri output is not defined"
  }

  assert {
    condition     = can(module.key_vault.redis_connection_string_secret_id)
    error_message = "redis_connection_string_secret_id output is not defined"
  }

  assert {
    condition     = can(module.key_vault.cosmos_endpoint_secret_id)
    error_message = "cosmos_endpoint_secret_id output is not defined"
  }

  assert {
    condition     = can(module.key_vault.cosmos_database_name_secret_id)
    error_message = "cosmos_database_name_secret_id output is not defined"
  }
}

run "validate_secrets_created" {
  command = plan

  variables {
    name_prefix          = "tftest-refarch-dev"
    resource_group_name  = "tftest-rg-regional"
    location             = "eastus"
    redis_connection_string = "tftest-redis:6380,password=test,ssl=True"
    cosmos_endpoint         = "https://tftest-cosmos.documents.azure.com:443/"
    cosmos_database_name    = "tftestdb"
    service_bus_connection_string = "Endpoint=sb://tftest.servicebus.windows.net/"
  }

  assert {
    condition     = can(module.key_vault.service_bus_connection_string_secret_id)
    error_message = "service_bus_connection_string_secret_id output should be defined"
  }
}

run "validate_service_bus_secret_optional" {
  command = plan

  variables {
    name_prefix          = "tftest-refarch-dev"
    resource_group_name  = "tftest-rg-regional"
    location             = "eastus"
    redis_connection_string = "tftest-redis:6380,password=test,ssl=True"
    cosmos_endpoint         = "https://tftest-cosmos.documents.azure.com:443/"
    cosmos_database_name    = "tftestdb"
    service_bus_connection_string = ""
  }

  assert {
    condition     = module.key_vault.service_bus_connection_string_secret_id == null
    error_message = "service_bus_connection_string_secret_id should be null when service_bus_connection_string is empty"
  }
}