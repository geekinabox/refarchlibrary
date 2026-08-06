locals {
  project_name = "edies"
  common_tags = {
    Project     = "EventDrivenIngestionEnrichedStorage"
    Environment = var.environment
    ManagedBy   = "terraform"
    Domain      = "event-driven-ingestion"
  }
}