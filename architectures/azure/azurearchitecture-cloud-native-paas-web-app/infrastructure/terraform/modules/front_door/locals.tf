locals {
  secondary_origin_enabled = var.secondary_origin_hostname != ""
  all_origin_ids = compact([
    azurerm_cdn_frontdoor_origin.primary.id,
    try(azurerm_cdn_frontdoor_origin.secondary[0].id, null),
  ])
}