resource "azurerm_cdn_frontdoor_firewall_policy" "this" {
  name                = "${var.name_prefix}-afd-wafpolicy"
  resource_group_name = var.resource_group_name
  sku_name            = "Premium_AzureFrontDoor"
  enabled             = true
  mode                = var.waf_mode

  managed_rule {
    type    = "Microsoft_DefaultRuleSet"
    version = "2.1"
    action  = "Block"
  }

  managed_rule {
    type    = "Microsoft_BotManagerRuleSet"
    version = "1.0"
    action  = "Block"
  }

  custom_rule {
    name                           = "RateLimitPerClientIP"
    action                         = "Block"
    type                           = "RateLimitRule"
    priority                       = 100
    rate_limit_duration_in_minutes = var.rate_limit_duration_minutes
    rate_limit_threshold           = var.rate_limit_threshold
    match_condition {
      match_variable     = "RemoteAddr"
      operator           = "IPMatch"
      negation_condition = false
      match_values       = ["*"]
    }
  }

  custom_rule {
    name     = "BlockOutboundKnownBadIPs"
    action   = "Block"
    type     = "MatchRule"
    priority = 200
    match_condition {
      match_variable     = "SocketAddr"
      operator           = "GeoMatch"
      negation_condition = false
      match_values       = var.blocked_country_codes
    }
  }

  tags = var.tags
}

resource "azurerm_cdn_frontdoor_profile" "this" {
  name                = "${var.name_prefix}-afd-profile"
  resource_group_name = var.resource_group_name
  sku_name            = "Premium_AzureFrontDoor"
  tags                = var.tags
}

resource "azurerm_cdn_frontdoor_endpoint" "this" {
  name                     = "${var.name_prefix}-afd-endpoint"
  cdn_frontdoor_profile_id = azurerm_cdn_frontdoor_profile.this.id
  tags                     = var.tags
}

resource "azurerm_cdn_frontdoor_origin_group" "this" {
  name                     = "${var.name_prefix}-afd-origin-group"
  cdn_frontdoor_profile_id = azurerm_cdn_frontdoor_profile.this.id
  session_affinity_enabled = false

  health_probe {
    interval_in_seconds = var.health_probe_interval_seconds
    path                = var.health_probe_path
    protocol            = "Https"
    request_type        = "GET"
  }

  load_balancing {
    additional_latency_in_milliseconds = var.additional_latency_ms
    sample_size                        = var.load_balancing_sample_size
    successful_samples_required        = var.load_balancing_successful_samples
  }
}

resource "azurerm_cdn_frontdoor_origin" "primary" {
  name                           = "${var.name_prefix}-afd-origin-primary"
  cdn_frontdoor_origin_group_id  = azurerm_cdn_frontdoor_origin_group.this.id
  enabled                        = true
  host_name                      = var.primary_origin_hostname
  http_port                      = 80
  https_port                     = 443
  origin_host_header             = var.primary_origin_host_header != "" ? var.primary_origin_host_header : var.primary_origin_hostname
  priority                       = 1
  weight                         = 100
  certificate_name_check_enabled = true

  dynamic "private_link" {
    for_each = var.primary_private_link_id != "" ? ["enabled"] : []
    content {
      location               = var.primary_location
      private_link_target_id = var.primary_private_link_id
      request_message        = "Front Door origin access for ${var.name_prefix}"
    }
  }
}

resource "azurerm_cdn_frontdoor_origin" "secondary" {
  count                          = var.secondary_origin_hostname != "" ? 1 : 0
  name                           = "${var.name_prefix}-afd-origin-secondary"
  cdn_frontdoor_origin_group_id  = azurerm_cdn_frontdoor_origin_group.this.id
  enabled                        = true
  host_name                      = var.secondary_origin_hostname
  http_port                      = 80
  https_port                     = 443
  origin_host_header             = var.secondary_origin_host_header != "" ? var.secondary_origin_host_header : var.secondary_origin_hostname
  priority                       = 1
  weight                         = 100
  certificate_name_check_enabled = true

  dynamic "private_link" {
    for_each = var.secondary_private_link_id != "" ? ["enabled"] : []
    content {
      location               = var.secondary_location
      private_link_target_id = var.secondary_private_link_id
      request_message        = "Front Door origin access for ${var.name_prefix}"
    }
  }
}

resource "azurerm_cdn_frontdoor_route" "this" {
  name                          = "${var.name_prefix}-afd-route-default"
  cdn_frontdoor_endpoint_id     = azurerm_cdn_frontdoor_endpoint.this.id
  cdn_frontdoor_origin_group_id = azurerm_cdn_frontdoor_origin_group.this.id
  cdn_frontdoor_origin_ids = compact([
    azurerm_cdn_frontdoor_origin.primary.id,
    try(azurerm_cdn_frontdoor_origin.secondary[0].id, null),
  ])
  supported_protocols    = ["Http", "Https"]
  patterns_to_match      = ["/*"]
  forwarding_protocol    = "HttpsOnly"
  link_to_default_domain = true
  https_redirect_enabled = true

  cache {
    query_string_caching_behavior = "IgnoreQueryString"
  }
}

resource "azurerm_cdn_frontdoor_security_policy" "waf_association" {
  name                     = "${var.name_prefix}-afd-security-policy"
  cdn_frontdoor_profile_id = azurerm_cdn_frontdoor_profile.this.id

  security_policies {
    firewall {
      cdn_frontdoor_firewall_policy_id = azurerm_cdn_frontdoor_firewall_policy.this.id
      association {
        domain {
          cdn_frontdoor_domain_id = azurerm_cdn_frontdoor_endpoint.this.id
        }
        patterns_to_match = ["/*"]
      }
    }
  }
}

resource "azurerm_cdn_frontdoor_custom_domain" "this" {
  count                    = var.custom_domain != "" ? 1 : 0
  name                     = "${var.name_prefix}-afd-custom-domain"
  cdn_frontdoor_profile_id = azurerm_cdn_frontdoor_profile.this.id
  host_name                = var.custom_domain

  tls {
    certificate_type = "ManagedCertificate"
    minimum_version  = "TLS12"
  }
}

resource "azurerm_cdn_frontdoor_custom_domain_association" "this" {
  count                          = var.custom_domain != "" ? 1 : 0
  cdn_frontdoor_custom_domain_id = azurerm_cdn_frontdoor_custom_domain.this[0].id
  cdn_frontdoor_route_ids        = [azurerm_cdn_frontdoor_route.this.id]
}

resource "azurerm_dns_txt_record" "domain_validation" {
  count               = var.custom_domain != "" ? 1 : 0
  name                = "_dnsauth.${trimsuffix(var.custom_domain, ".${var.dns_zone_name}")}"
  resource_group_name = var.resource_group_name
  zone_name           = var.dns_zone_name
  ttl                 = 3600
  record {
    value = one(azurerm_cdn_frontdoor_custom_domain.this[*].validation_token)
  }
}