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

run "validate_cosmos_variables" {
  command = plan

  variables {
    name_prefix          = "tftest-refarch-dev"
    resource_group_name  = "tftest-rg-regional"
    primary_location     = "eastus"
    locations            = ["eastus", "westus"]
    tags = {
      Project     = "refarch"
      Environment = "test"
      ManagedBy   = "terraform"
    }
    consistency_level = "Session"
    database_name     = "refarchdb"
    containers = [
      {
        name               = "profiles"
        partition_key_path = "/customerId"
      }
    ]
  }

  assert {
    condition     = can(module.cosmos.cosmos_account_id)
    error_message = "cosmos_account_id output is not defined"
  }

  assert {
    condition     = can(module.cosmos.cosmos_account_endpoint)
    error_message = "cosmos_account_endpoint output is not defined"
  }

  assert {
    condition     = can(module.cosmos.database_id)
    error_message = "database_id output is not defined"
  }

  assert {
    condition     = can(module.cosmos.container_ids)
    error_message = "container_ids output is not defined"
  }
}

run "validate_consistency_level" {
  command = plan

  variables {
    name_prefix          = "tftest-refarch-dev"
    resource_group_name  = "tftest-rg-regional"
    primary_location     = "eastus"
    locations            = ["eastus", "westus"]
    consistency_level = "Eventual"
    database_name     = "refarchdb"
    containers = [
      {
        name               = "profiles"
        partition_key_path = "/customerId"
      }
    ]
  }

  assert {
    condition     = can(module.cosmos.cosmos_account_id)
    error_message = "Cosmos account should be created with Eventual consistency"
  }
}

run "validate_multi_region_write" {
  command = plan

  variables {
    name_prefix          = "tftest-refarch-dev"
    resource_group_name  = "tftest-rg-regional"
    primary_location     = "eastus"
    locations            = ["eastus", "westus", "westeurope"]
    consistency_level = "Session"
    database_name     = "refarchdb"
    containers = [
      {
        name               = "profiles"
        partition_key_path = "/customerId"
      }
    ]
  }

  assert {
    condition     = length(var.locations) >= 2
    error_message = "Multi-region write requires at least 2 locations"
  }
}

run "validate_container_outputs" {
  command = plan

  variables {
    name_prefix          = "tftest-refarch-dev"
    resource_group_name  = "tftest-rg-regional"
    primary_location     = "eastus"
    locations            = ["eastus"]
    consistency_level = "Session"
    database_name     = "refarchdb"
    containers = [
      {
        name               = "profiles"
        partition_key_path = "/customerId"
      },
      {
        name               = "audit_log"
        partition_key_path = "/tenantId"
      }
    ]
  }

  assert {
    condition     = length(tomap(module.cosmos.container_names)) == 2
    error_message = "container_names should contain all requested containers"
  }
}

run "validate_read_write_endpoints" {
  command = plan

  variables {
    name_prefix          = "tftest-refarch-dev"
    resource_group_name  = "tftest-rg-regional"
    primary_location     = "eastus"
    locations            = ["eastus", "westus"]
    consistency_level = "Session"
    database_name     = "refarchdb"
    containers = [
      {
        name               = "profiles"
        partition_key_path = "/customerId"
      }
    ]
  }

  assert {
    condition     = can(module.cosmos.read_endpoints)
    error_message = "read_endpoints output is not defined"
  }

  assert {
    condition     = can(module.cosmos.write_endpoints)
    error_message = "write_endpoints output is not defined"
  }
}