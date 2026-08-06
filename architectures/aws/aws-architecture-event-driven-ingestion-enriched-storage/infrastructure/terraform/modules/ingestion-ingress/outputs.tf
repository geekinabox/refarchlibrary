output "event_bus_name" {
  description = "EventBridge custom bus name"
  value       = aws_cloudwatch_event_bus.ingestion.name
}

output "event_bus_arn" {
  description = "EventBridge custom bus ARN"
  value       = aws_cloudwatch_event_bus.ingestion.arn
}

output "presigned_url_function_name" {
  description = "Presigned URL Lambda function name"
  value       = aws_lambda_function.presigned_url.function_name
}

output "presigned_url_function_arn" {
  description = "Presigned URL Lambda function ARN"
  value       = aws_lambda_function.presigned_url.arn
}

output "presigned_url_function_url" {
  description = "Presigned URL Lambda function URL endpoint"
  value       = aws_lambda_function_url.presigned_url.function_url
}

output "validation_function_name" {
  description = "Validation Lambda function name"
  value       = aws_lambda_function.validation.function_name
}

output "validation_function_arn" {
  description = "Validation Lambda function ARN"
  value       = aws_lambda_function.validation.arn
}

output "validation_function_role_arn" {
  description = "Validation Lambda IAM role ARN"
  value       = aws_iam_role.validation_lambda.arn
}

output "s3_object_created_rule_name" {
  description = "EventBridge rule name for S3 ObjectCreated events"
  value       = aws_cloudwatch_event_rule.s3_object_created.name
}

output "lambda_security_group_id" {
  description = "Security group ID for ingress Lambda functions"
  value       = aws_security_group.lambda.id
}