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

output "enrichment_queue_url" {
  description = "Enrichment SQS queue URL"
  value       = module.ingestion_messaging.queue_url
}

output "enrichment_queue_arn" {
  description = "Enrichment SQS queue ARN"
  value       = module.ingestion_messaging.queue_arn
}

output "enrichment_dlq_url" {
  description = "Enrichment dead-letter queue URL"
  value       = module.ingestion_messaging.dlq_url
}

output "enrichment_function_name" {
  description = "Enrichment Lambda function name"
  value       = module.ingestion_enrichment.enrichment_function_name
}

output "state_table_name" {
  description = "DynamoDB state table name"
  value       = module.ingestion_enrichment.state_table_name
}

output "textract_sns_topic_arn" {
  description = "SNS topic ARN for Textract async completion"
  value       = module.ingestion_enrichment.textract_sns_topic_arn
}

output "processing_cluster_name" {
  description = "ECS cluster name for processing tier"
  value       = module.ingestion_processing.cluster_name
}

output "processing_service_name" {
  description = "ECS service name for processing consumer"
  value       = module.ingestion_processing.service_name
}

output "consumer_task_role_arn" {
  description = "IAM role ARN for the processing consumer task"
  value       = module.ingestion_processing.consumer_task_role_arn
}

output "message_age_alarm_arn" {
  description = "CloudWatch alarm for message age SLA breach"
  value       = module.ingestion_processing.message_age_alarm_arn
}

output "auto_accept_rate_alarm_arn" {
  description = "CloudWatch alarm for auto-accept rate deviation"
  value       = module.ingestion_processing.auto_accept_rate_alarm_arn
}

output "consumer_failure_alarm_arn" {
  description = "CloudWatch alarm for consumer task failure"
  value       = module.ingestion_processing.consumer_failure_alarm_arn
}

output "consumer_config_secret_arn" {
  description = "Secrets Manager secret ARN for consumer business configuration"
  value       = module.ingestion_processing.consumer_config_secret_arn
}