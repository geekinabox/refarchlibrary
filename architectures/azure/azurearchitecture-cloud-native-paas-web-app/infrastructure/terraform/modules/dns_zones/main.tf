resource "azurerm_dns_zone" "this" {
  name                = var.domain_name
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

resource "azurerm_dns_cname_record" "apex_to_front_door" {
  count               = var.front_door_endpoint_hostname != "" ? 1 : 0
  name                = "@"
  resource_group_name = var.resource_group_name
  zone_name           = azurerm_dns_zone.this.name
  ttl                 = 300
  record              = var.front_door_endpoint_hostname
}

resource "azurerm_dns_cname_record" "www_to_front_door" {
  count               = var.create_www_record && var.front_door_endpoint_hostname != "" ? 1 : 0
  name                = "www"
  resource_group_name = var.resource_group_name
  zone_name           = azurerm_dns_zone.this.name
  ttl                 = 300
  record              = var.front_door_endpoint_hostname
}

resource "azurerm_dns_a_record" "apex_alias_front_door" {
  count               = var.front_door_endpoint_hostname != "" && var.use_alias_record ? 1 : 0
  name                = "@"
  resource_group_name = var.resource_group_name
  zone_name           = azurerm_dns_zone.this.name
  ttl                 = 300

  target_resource_id = var.front_door_endpoint_id
}

resource "azurerm_dns_a_record" "www_alias_front_door" {
  count               = var.create_www_record && var.front_door_endpoint_hostname != "" && var.use_alias_record ? 1 : 0
  name                = "www"
  resource_group_name = var.resource_group_name
  zone_name           = azurerm_dns_zone.this.name
  ttl                 = 300

  target_resource_id = var.front_door_endpoint_id
}