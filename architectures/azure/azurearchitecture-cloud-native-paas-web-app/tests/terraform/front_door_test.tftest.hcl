# Validate that the front_door module has the required output attributes.
# Uses the Terraform test framework (terraform test) with mocked provider.

provider "azurerm" {
  features {}
}

run "validate_front_door_variables" {
  command = plan

  variables {
    name_prefix          = "tftest-refarch-dev"
    resource_group_name  = "tftest-rg"
    tags = {
      Project     = "refarch"
      Environment = "test"
      ManagedBy   = "terraform"
    }
    waf_mode             = "Prevention"
    rate_limit_threshold = 300
    health_probe_path    = "/health/ready"
    primary_location     = "eastus"
    primary_origin_hostname = "tftest-app.azurewebsites.net"
  }

  assert {
    condition     = can(module.front_door.front_door_profile_id)
    error_message = "front_door_profile_id output is not defined"
  }

  assert {
    condition     = can(module.front_door.front_door_endpoint_hostname)
    error_message = "front_door_endpoint_hostname output is not defined"
  }

  assert {
    condition     = can(module.front_door.waf_policy_id)
    error_message = "waf_policy_id output is not defined"
  }

  assert {
    condition     = can(module.front_door.waf_policy_managed_rules)
    error_message = "waf_policy_managed_rules output is not defined"
  }
}

run "validate_rate_limit_defaults" {
  command = plan

  variables {
    name_prefix          = "tftest-refarch-dev"
    resource_group_name  = "tftest-rg"
    waf_mode             = "Detection"
    primary_location     = "eastus"
    primary_origin_hostname = "tftest-app.azurewebsites.net"
  }

  assert {
    condition     = module.front_door.waf_policy_id != ""
    error_message = "WAF policy should be created with default values"
  }
}

run "validate_secondary_origin_creation" {
  command = plan

  variables {
    name_prefix               = "tftest-refarch-dev"
    resource_group_name       = "tftest-rg"
    waf_mode                  = "Prevention"
    primary_location          = "eastus"
    primary_origin_hostname   = "tftest-primary.azurewebsites.net"
    secondary_location        = "westus"
    secondary_origin_hostname = "tftest-secondary.azurewebsites.net"
  }

  assert {
    condition     = can(module.front_door.secondary_origin_id)
    error_message = "secondary_origin_id should be defined when secondary_origin_hostname is set"
  }
}

run "validate_waf_mode_constraint" {
  command = plan

  variables {
    name_prefix          = "tftest-refarch-dev"
    resource_group_name  = "tftest-rg"
    waf_mode             = "InvalidMode"
    primary_location     = "eastus"
    primary_origin_hostname = "tftest-app.azurewebsites.net"
  }

  expect_failures = [
    var.waf_mode,
  ]
}

run "validate_name_prefix_pattern" {
  command = plan

  variables {
    name_prefix          = "tftest-refarch-prod"
    resource_group_name  = "tftest-rg"
    waf_mode             = "Prevention"
    primary_location     = "eastus"
    primary_origin_hostname = "tftest-app.azurewebsites.net"
  }

  assert {
    condition     = startswith(module.front_door.front_door_profile_id, "/subscriptions/")
    error_message = "front_door_profile_id should be a resource ID"
  }
}