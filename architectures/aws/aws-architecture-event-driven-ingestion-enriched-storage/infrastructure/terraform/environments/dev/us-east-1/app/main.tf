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
  presigned_url_lambda_source_dir = abspath("${path.root}/../../../../apps/presigned-url-lambda")
  max_object_size_bytes           = 104857600
}