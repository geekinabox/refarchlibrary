output "enrichment_function_name" {
  description = "Enrichment Lambda function name"
  value       = aws_lambda_function.enrichment.function_name
}

output "enrichment_function_arn" {
  description = "Enrichment Lambda function ARN"
  value       = aws_lambda_function.enrichment.arn
}

output "state_table_name" {
  description = "DynamoDB state table name"
  value       = aws_dynamodb_table.state.name
}

output "state_table_arn" {
  description = "DynamoDB state table ARN"
  value       = aws_dynamodb_table.state.arn
}

output "textract_sns_topic_arn" {
  description = "SNS topic ARN for Textract async job completion notifications"
  value       = aws_sns_topic.textract_completion.arn
}

output "security_group_id" {
  description = "Security group ID for enrichment Lambda"
  value       = aws_security_group.enrichment_lambda.id
}