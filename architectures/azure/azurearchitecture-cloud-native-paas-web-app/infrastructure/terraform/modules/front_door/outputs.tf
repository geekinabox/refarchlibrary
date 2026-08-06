output "front_door_profile_id" {
  description = "ID of the Front Door Premium profile"
  value       = azurerm_cdn_frontdoor_profile.this.id
}

output "front_door_endpoint_id" {
  description = "ID of the Front Door endpoint"
  value       = azurerm_cdn_frontdoor_endpoint.this.id
}

output "front_door_endpoint_hostname" {
  description = "Default hostname of the Front Door endpoint"
  value       = azurerm_cdn_frontdoor_endpoint.this.host_name
}

output "front_door_origin_group_id" {
  description = "ID of the Front Door origin group"
  value       = azurerm_cdn_frontdoor_origin_group.this.id
}

output "waf_policy_id" {
  description = "ID of the WAF policy"
  value       = azurerm_cdn_frontdoor_firewall_policy.this.id
}

output "waf_policy_managed_rules" {
  description = "List of managed rule sets applied to the WAF policy"
  value       = ["Microsoft_DefaultRuleSet_v2.1", "Microsoft_BotManagerRuleSet_v1.0"]
}

output "custom_domain_validation_token" {
  description = "DNS TXT record value for custom domain validation"
  value       = var.custom_domain != "" ? one(azurerm_cdn_frontdoor_custom_domain.this[*].validation_token) : null
}

output "primary_origin_id" {
  description = "ID of the primary origin"
  value       = azurerm_cdn_frontdoor_origin.primary.id
}

output "secondary_origin_id" {
  description = "ID of the secondary origin, if created"
  value       = try(azurerm_cdn_frontdoor_origin.secondary[0].id, null)
}