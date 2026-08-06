output "queue_url" {
  description = "Primary SQS queue URL"
  value       = aws_sqs_queue.primary.url
}

output "queue_arn" {
  description = "Primary SQS queue ARN"
  value       = aws_sqs_queue.primary.arn
}

output "queue_name" {
  description = "Primary SQS queue name"
  value       = aws_sqs_queue.primary.name
}

output "dlq_url" {
  description = "Dead-letter queue URL"
  value       = aws_sqs_queue.dlq.url
}

output "dlq_arn" {
  description = "Dead-letter queue ARN"
  value       = aws_sqs_queue.dlq.arn
}

output "dlq_name" {
  description = "Dead-letter queue name"
  value       = aws_sqs_queue.dlq.name
}

output "dlq_depth_alarm_arn" {
  description = "DLQ depth alarm ARN"
  value       = aws_cloudwatch_metric_alarm.dlq_depth.arn
}