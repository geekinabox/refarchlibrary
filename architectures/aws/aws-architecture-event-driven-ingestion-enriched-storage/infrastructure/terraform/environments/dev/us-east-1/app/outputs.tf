output "landing_bucket_id" {
  description = "Landing S3 bucket ID"
  value       = module.ingestion_storage.landing_bucket_id
}

output "landing_bucket_arn" {
  description = "Landing S3 bucket ARN"
  value       = module.ingestion_storage.landing_bucket_arn
}

output "kms_key_arn" {
  description = "Ingestion KMS key ARN"
  value       = module.ingestion_storage.kms_key_arn
}

output "event_bus_name" {
  description = "EventBridge custom bus name"
  value       = module.ingestion_ingress.event_bus_name
}

output "presigned_url_function_url" {
  description = "Presigned URL Lambda function URL endpoint"
  value       = module.ingestion_ingress.presigned_url_function_url
}

output "validation_function_name" {
  description = "Validation Lambda function name"
  value       = module.ingestion_ingress.validation_function_name
}