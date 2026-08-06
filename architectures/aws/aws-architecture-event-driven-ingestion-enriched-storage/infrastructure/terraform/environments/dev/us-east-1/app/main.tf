module "ingestion_storage" {
  source = "../../../../modules/ingestion-storage"

  project_name                     = local.project_name
  environment                      = var.environment
  tags                             = local.common_tags
  force_destroy_bucket             = var.force_destroy_bucket
  landing_intelligent_tiering_days = 30
  landing_glacier_ir_days          = 90
  evidence_retention_days          = 90
  quarantine_retention_days        = 30
  archive_retention_days           = 2557
}

module "ingestion_messaging" {
  source = "../../../../modules/ingestion-messaging"

  project_name               = local.project_name
  environment                = var.environment
  tags                       = local.common_tags
  visibility_timeout_seconds = 360
  max_receive_count          = 5
  allowed_producer_arns      = []
  allowed_consumer_arns      = []
}

module "ingestion_enrichment" {
  source = "../../../../modules/ingestion-enrichment"

  project_name                   = local.project_name
  environment                    = var.environment
  tags                           = local.common_tags
  landing_bucket_id              = module.ingestion_storage.landing_bucket_id
  landing_bucket_arn             = module.ingestion_storage.landing_bucket_arn
  kms_key_arn                    = module.ingestion_storage.kms_key_arn
  kms_key_id                     = module.ingestion_storage.kms_key_id
  vpc_id                         = var.vpc_id
  private_subnet_ids             = var.private_subnet_ids
  enrichment_queue_url           = module.ingestion_messaging.queue_url
  enrichment_queue_arn           = module.ingestion_messaging.queue_arn
  enrichment_lambda_source_dir   = abspath("${path.root}/../../../../apps/enrichment-lambda")
  pitr_enabled                   = true
  confidence_threshold_critical  = 0.95
  confidence_threshold_secondary = 0.85
  confidence_threshold_low       = 0.70
}

module "ingestion_ingress" {
  source = "../../../../modules/ingestion-ingress"

  project_name                    = local.project_name
  environment                     = var.environment
  tags                            = local.common_tags
  landing_bucket_id               = module.ingestion_storage.landing_bucket_id
  landing_bucket_arn              = module.ingestion_storage.landing_bucket_arn
  kms_key_arn                     = module.ingestion_storage.kms_key_arn
  kms_key_id                      = module.ingestion_storage.kms_key_id
  vpc_id                          = var.vpc_id
  private_subnet_ids              = var.private_subnet_ids
  enrichment_queue_url            = module.ingestion_messaging.queue_url
  enrichment_queue_arn            = module.ingestion_messaging.queue_arn
  state_table_name                = module.ingestion_enrichment.state_table_name
  state_table_arn                 = module.ingestion_enrichment.state_table_arn
  textract_sns_topic_arn          = module.ingestion_enrichment.textract_sns_topic_arn
  presigned_url_lambda_source_dir = abspath("${path.root}/../../../../apps/presigned-url-lambda")
  validation_lambda_source_dir    = abspath("${path.root}/../../../../apps/validation-lambda")
  max_object_size_bytes           = 104857600
  validation_concurrency_limit    = 100
}

module "ingestion_processing" {
  source = "../../../../modules/ingestion-processing"

  project_name                   = local.project_name
  environment                    = var.environment
  tags                           = local.common_tags
  vpc_id                         = var.vpc_id
  private_subnet_ids             = var.private_subnet_ids
  kms_key_arn                    = module.ingestion_storage.kms_key_arn
  kms_key_id                     = module.ingestion_storage.kms_key_id
  landing_bucket_id              = module.ingestion_storage.landing_bucket_id
  landing_bucket_arn             = module.ingestion_storage.landing_bucket_arn
  enrichment_queue_url           = module.ingestion_messaging.queue_url
  enrichment_queue_arn           = module.ingestion_messaging.queue_arn
  state_table_name               = module.ingestion_enrichment.state_table_name
  state_table_arn                = module.ingestion_enrichment.state_table_arn
  event_bus_arn                  = module.ingestion_ingress.event_bus_arn
  event_bus_name                 = module.ingestion_ingress.event_bus_name
  container_image                = var.consumer_container_image
  consumer_cpu                   = 1024
  consumer_memory                = 2048
  consumer_min_capacity          = var.consumer_min_capacity
  consumer_max_capacity          = var.consumer_max_capacity
  confidence_threshold_critical  = 0.95
  confidence_threshold_secondary = 0.85
  confidence_threshold_low       = 0.70
  alarm_actions                  = var.alarm_actions
}