provider "azurerm" {
  features {}
}

run "validate_dns_zone_outputs" {
  command = plan

  variables {
    domain_name        = "tftest.example.com"
    resource_group_name = "tftest-rg"
    front_door_endpoint_hostname = "tftest-fd.azurefd.net"
  }

  assert {
    condition     = can(module.dns_zones.dns_zone_id)
    error_message = "dns_zone_id output is not defined"
  }

  assert {
    condition     = can(module.dns_zones.dns_zone_name_servers)
    error_message = "dns_zone_name_servers output is not defined"
  }
}

run "validate_cname_creation" {
  command = plan

  variables {
    domain_name        = "tftest.example.com"
    resource_group_name = "tftest-rg"
    front_door_endpoint_hostname = "tftest-fd.azurefd.net"
    create_www_record  = true
  }

  assert {
    condition     = can(module.dns_zones.www_cname_record_fqdn)
    error_message = "www_cname_record_fqdn should be defined when create_www_record is true"
  }
}

run "validate_alias_record_mode" {
  command = plan

  variables {
    domain_name        = "tftest.example.com"
    resource_group_name = "tftest-rg"
    front_door_endpoint_hostname = "tftest-fd.azurefd.net"
    front_door_endpoint_id       = "/subscriptions/test/resourceGroups/tftest-rg/providers/Microsoft.Cdn/profiles/tftest-fd/endpoints/tftest-fd"
    use_alias_record   = true
    create_www_record  = false
  }

  assert {
    condition     = can(module.dns_zones.apex_cname_record_fqdn)
    error_message = "apex_cname_record_fqdn should be defined"
  }
}