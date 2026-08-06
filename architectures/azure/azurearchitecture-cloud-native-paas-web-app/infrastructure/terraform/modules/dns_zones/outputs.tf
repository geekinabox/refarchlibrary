output "dns_zone_id" {
  description = "ID of the Azure DNS zone"
  value       = azurerm_dns_zone.this.id
}

output "dns_zone_name_servers" {
  description = "Name servers for the DNS zone"
  value       = azurerm_dns_zone.this.name_servers
}

output "dns_zone_max_number_of_record_sets" {
  description = "Maximum number of record sets in the zone"
  value       = azurerm_dns_zone.this.number_of_record_sets
}

output "apex_cname_record_fqdn" {
  description = "FQDN of the apex CNAME record"
  value       = try(azurerm_dns_cname_record.apex_to_front_door[0].fqdn, null)
}

output "www_cname_record_fqdn" {
  description = "FQDN of the www CNAME record"
  value       = try(azurerm_dns_cname_record.www_to_front_door[0].fqdn, null)
}