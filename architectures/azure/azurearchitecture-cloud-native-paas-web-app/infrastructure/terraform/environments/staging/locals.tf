locals {
  project_name = "refarch"
  environment  = "staging"

  name_prefix = "${local.project_name}-${local.environment}"

  common_tags = {
    Project     = local.project_name
    Environment = local.environment
    ManagedBy   = "terraform"
    Archetype   = "cloud-native-paas-web-app"
  }
}