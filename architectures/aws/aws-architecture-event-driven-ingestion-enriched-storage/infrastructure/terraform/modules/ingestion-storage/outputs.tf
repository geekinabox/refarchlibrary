output "landing_bucket_id" {
  description = "Landing S3 bucket ID"
  value       = aws_s3_bucket.landing.id
}

output "landing_bucket_arn" {
  description = "Landing S3 bucket ARN"
  value       = aws_s3_bucket.landing.arn
}

output "kms_key_arn" {
  description = "Ingestion KMS key ARN"
  value       = aws_kms_key.ingestion.arn
}

output "kms_key_id" {
  description = "Ingestion KMS key ID"
  value       = aws_kms_key.ingestion.key_id
}