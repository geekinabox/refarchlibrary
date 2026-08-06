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
  cosmos_endpoint            = module.cosmos.cosmos_account_endpoint
  cosmos_database_name       = module.cosmos.database_name
  service_bus_namespace      = module.service_bus.service_bus_namespace_fqdn
  key_vault_uri              = module.key_vault.key_vault_uri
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

# Service Bus (Premium, domain events queue + topic)
module "service_bus" {
  source = "../../modules/service_bus"

  name_prefix         = "${local.name_prefix}-${var.location}"
  resource_group_name = azurerm_resource_group.regional.name
  location            = var.location
  tags                = local.common_tags

  capacity                   = var.service_bus_capacity
  max_delivery_count         = var.service_bus_max_delivery_count
  private_endpoint_subnet_id = azurerm_subnet.private_endpoints.id
  private_dns_zone_ids       = []
}

# Event Grid system topic
module "event_grid" {
  source = "../../modules/event_grid"

  name_prefix         = local.name_prefix
  resource_group_name = azurerm_resource_group.regional.name
  tags                = local.common_tags

  source_resource_id       = azurerm_resource_group.regional.id
  service_bus_queue_id     = module.service_bus.domain_events_queue_id
  dead_letter_container_id = module.dead_letter_processor.event_grid_dead_letter_container_id
  max_delivery_attempts    = 10
  event_ttl                = 1440
}

# Dead-letter processor (DLQ storage, monitoring, alerts)
module "dead_letter_processor" {
  source = "../../modules/dead_letter_processor"

  name_prefix         = "${local.name_prefix}-${var.location}"
  resource_group_name = azurerm_resource_group.regional.name
  location            = var.location
  tags                = local.common_tags

  service_bus_namespace_id      = module.service_bus.service_bus_namespace_id
  managed_identity_principal_id = module.app_service.managed_identity_principal_id
  alert_severity                = var.dlq_alert_severity
  dlq_blob_count_threshold      = var.dlq_blob_count_threshold
  private_endpoint_subnet_id    = azurerm_subnet.private_endpoints.id
  private_dns_zone_ids          = []
}

# Key Vault for secret references
module "key_vault" {
  source = "../../modules/key_vault"

  name_prefix         = local.name_prefix
  resource_group_name = azurerm_resource_group.regional.name
  location            = var.location
  tags                = local.common_tags

  redis_connection_string       = module.redis_cache.redis_cache_connection_string
  cosmos_endpoint               = module.cosmos.cosmos_account_endpoint
  cosmos_database_name          = module.cosmos.database_name
  service_bus_connection_string = module.service_bus.service_bus_namespace_endpoint

  private_endpoint_subnet_id = azurerm_subnet.private_endpoints.id
  private_dns_zone_ids       = []
}

# Managed Identity RBAC: Cosmos DB Data Contributor
resource "azurerm_role_assignment" "mi_cosmos_data_contributor" {
  scope                = module.cosmos.cosmos_account_id
  role_definition_name = "Cosmos DB Built-in Data Contributor"
  principal_id         = module.app_service.managed_identity_principal_id
}

# Managed Identity RBAC: Service Bus Data Sender
resource "azurerm_role_assignment" "mi_service_bus_sender" {
  scope                = module.service_bus.service_bus_namespace_id
  role_definition_name = "Azure Service Bus Data Sender"
  principal_id         = module.app_service.managed_identity_principal_id
}

# Managed Identity RBAC: Service Bus Data Receiver
resource "azurerm_role_assignment" "mi_service_bus_receiver" {
  scope                = module.service_bus.service_bus_namespace_id
  role_definition_name = "Azure Service Bus Data Receiver"
  principal_id         = module.app_service.managed_identity_principal_id
}

# Managed Identity RBAC: DLQ Storage Blob Data Contributor (for DLQ Processor worker)
resource "azurerm_role_assignment" "mi_dlq_storage_blob_contributor" {
  scope                = module.dead_letter_processor.dlq_storage_account_id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = module.app_service.managed_identity_principal_id
}