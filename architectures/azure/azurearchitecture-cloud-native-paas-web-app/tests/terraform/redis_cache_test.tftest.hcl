provider "azurerm" {
  features {
    key_vault {
      purge_soft_delete_on_destroy    = false
      recover_soft_deleted_key_vaults = true
    }
  }
}

run "validate_redis_variables" {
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
    sku_name  = "Standard"
    family    = "C"
    capacity  = 2
  }

  assert {
    condition     = can(module.redis_cache.redis_cache_id)
    error_message = "redis_cache_id output is not defined"
  }

  assert {
    condition     = can(module.redis_cache.redis_cache_hostname)
    error_message = "redis_cache_hostname output is not defined"
  }

  assert {
    condition     = can(module.redis_cache.redis_cache_ssl_port)
    error_message = "redis_cache_ssl_port output is not defined"
  }
}

run "validate_redis_sku_defaults" {
  command = plan

  variables {
    name_prefix          = "tftest-refarch-dev-eastus"
    resource_group_name  = "tftest-rg-regional"
    location             = "eastus"
    sku_name  = "Standard"
    family    = "C"
    capacity  = 1
  }

  assert {
    condition     = can(module.redis_cache.redis_cache_primary_key)
    error_message = "redis_cache_primary_key output is not defined"
  }
}

run "validate_redis_connection_string" {
  command = plan

  variables {
    name_prefix          = "tftest-refarch-dev-eastus"
    resource_group_name  = "tftest-rg-regional"
    location             = "eastus"
    sku_name  = "Standard"
    family    = "C"
    capacity  = 2
  }

  assert {
    condition     = can(module.redis_cache.redis_cache_connection_string)
    error_message = "redis_cache_connection_string output is not defined"
  }
}

run "validate_premium_tier" {
  command = plan

  variables {
    name_prefix          = "tftest-refarch-dev-eastus"
    resource_group_name  = "tftest-rg-regional"
    location             = "eastus"
    sku_name  = "Premium"
    family    = "P"
    capacity  = 1
  }

  assert {
    condition     = contains(["Basic", "Standard", "Premium"], var.sku_name)
    error_message = "SKU name must be a valid Redis tier"
  }
}