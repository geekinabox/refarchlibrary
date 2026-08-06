# Global resource group for shared services (Front Door, DNS)
resource "azurerm_resource_group" "this" {
  name     = "${local.name_prefix}-rg-global"
  location = var.location
  tags     = local.common_tags
}

# Regional resource group for compute, data, and cache
resource "azurerm_resource_group" "regional" {
  name     = "${local.name_prefix}-rg-${var.location}"
  location = var.location
  tags     = local.common_tags
}

# Regional VNet for private endpoints and VNet integration
resource "azurerm_virtual_network" "this" {
  name                = "${local.name_prefix}-vnet-${var.location}"
  location            = var.location
  resource_group_name = azurerm_resource_group.regional.name
  address_space       = var.vnet_address_space
  tags                = local.common_tags
}

resource "azurerm_subnet" "vnet_integration" {
  name                 = "${local.name_prefix}-snet-vnetint-${var.location}"
  resource_group_name  = azurerm_resource_group.regional.name
  virtual_network_name = azurerm_virtual_network.this.name
  address_prefixes     = var.vnet_integration_subnet_prefixes

  delegation {
    name = "app-service-delegation"
    service_delegation {
      name    = "Microsoft.Web/serverFarms"
      actions = ["Microsoft.Network/virtualNetworks/subnets/action"]
    }
  }
}

resource "azurerm_subnet" "private_endpoints" {
  name                 = "${local.name_prefix}-snet-pe-${var.location}"
  resource_group_name  = azurerm_resource_group.regional.name
  virtual_network_name = azurerm_virtual_network.this.name
  address_prefixes     = var.private_endpoint_subnet_prefixes
}

# App Service (Linux, .NET 8, zone-redundant P1v3, staging slot)
module "app_service" {
  source = "../../modules/app_service"

  name_prefix         = "${local.name_prefix}-${var.location}"
  resource_group_name = azurerm_resource_group.regional.name
  location            = var.location
  tags                = local.common_tags

  sku_name                   = var.app_service_sku
  zone_balancing_enabled     = var.app_service_zone_balanced
  minimum_instance_count     = var.app_service_min_instances
  dotnet_version             = var.dotnet_version
  health_check_path          = var.health_probe_path
  vnet_integration_subnet_id = azurerm_subnet.vnet_integration.id
  private_endpoint_subnet_id = azurerm_subnet.private_endpoints.id
  private_dns_zone_ids       = []
  redis_connection_string    = module.redis_cache.redis_cache_connection_string
}

# Cosmos DB (NoSQL API, multi-region write, autoscale, partition key /customerId)
module "cosmos" {
  source = "../../modules/cosmos"

  name_prefix         = local.name_prefix
  resource_group_name = azurerm_resource_group.regional.name
  primary_location    = var.location
  locations           = compact([var.location, var.secondary_location])
  tags                = local.common_tags

  consistency_level          = var.cosmos_consistency_level
  database_name              = var.cosmos_database_name
  private_endpoint_subnet_id = azurerm_subnet.private_endpoints.id
  private_dns_zone_ids       = []

  containers = [
    {
      name                     = "profiles"
      partition_key_path       = "/customerId"
      partition_key_version    = 2
      autoscale_max_throughput = var.cosmos_autoscale_max_throughput
      default_ttl              = -1
    }
  ]
}

# Azure Cache for Redis (Standard C2, session / token state)
module "redis_cache" {
  source = "../../modules/redis_cache"

  name_prefix         = "${local.name_prefix}-${var.location}"
  resource_group_name = azurerm_resource_group.regional.name
  location            = var.location
  tags                = local.common_tags

  sku_name                   = var.redis_sku
  family                     = var.redis_family
  capacity                   = var.redis_capacity
  eviction_policy            = var.redis_eviction_policy
  private_endpoint_subnet_id = azurerm_subnet.private_endpoints.id
  private_dns_zone_ids       = []
}

# Global ingress (Front Door Premium) with App Service origins
module "front_door" {
  source = "../../modules/front_door"

  name_prefix         = local.name_prefix
  resource_group_name = azurerm_resource_group.this.name
  tags                = local.common_tags

  waf_mode             = var.waf_mode
  rate_limit_threshold = var.rate_limit_threshold

  health_probe_path                 = var.health_probe_path
  health_probe_interval_seconds     = var.health_probe_interval_seconds
  additional_latency_ms             = var.additional_latency_ms
  load_balancing_sample_size        = var.load_balancing_sample_size
  load_balancing_successful_samples = var.load_balancing_successful_samples

  primary_location           = var.location
  primary_origin_hostname    = module.app_service.app_service_default_hostname
  primary_origin_host_header = var.primary_origin_host_header
  primary_private_link_id    = module.app_service.private_endpoint_id

  secondary_location           = var.secondary_location
  secondary_origin_hostname    = var.secondary_origin_hostname
  secondary_origin_host_header = var.secondary_origin_host_header
  secondary_private_link_id    = var.secondary_private_link_id

  custom_domain         = var.custom_domain
  dns_zone_name         = var.domain_name
  blocked_country_codes = var.blocked_country_codes
}

module "dns_zones" {
  source = "../../modules/dns_zones"

  domain_name         = var.domain_name
  resource_group_name = azurerm_resource_group.this.name
  tags                = local.common_tags

  front_door_endpoint_hostname = module.front_door.front_door_endpoint_hostname
  front_door_endpoint_id       = module.front_door.front_door_endpoint_id

  create_www_record = var.create_www_record
  use_alias_record  = var.use_alias_record
}