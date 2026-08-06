output "cluster_name" {
  description = "ECS cluster name"
  value       = aws_ecs_cluster.processing.name
}

output "cluster_arn" {
  description = "ECS cluster ARN"
  value       = aws_ecs_cluster.processing.arn
}

output "service_name" {
  description = "ECS service name"
  value       = aws_ecs_service.consumer.name
}

output "service_arn" {
  description = "ECS service ARN"
  value       = aws_ecs_service.consumer.arn
}

output "task_definition_arn" {
  description = "ECS task definition ARN"
  value       = aws_ecs_task_definition.consumer.arn
}

output "consumer_task_role_arn" {
  description = "IAM role ARN for consumer task (use with queue policy if needed)"
  value       = aws_iam_role.consumer_task.arn
}

output "consumer_security_group_id" {
  description = "Security group ID for consumer tasks"
  value       = aws_security_group.consumer.id
}

output "message_age_alarm_arn" {
  description = "CloudWatch alarm ARN for message age SLA"
  value       = aws_cloudwatch_metric_alarm.message_age.arn
}

output "auto_accept_rate_alarm_arn" {
  description = "CloudWatch alarm ARN for auto-accept rate deviation"
  value       = aws_cloudwatch_metric_alarm.auto_accept_rate.arn
}

output "consumer_failure_alarm_arn" {
  description = "CloudWatch alarm ARN for consumer task failure"
  value       = aws_cloudwatch_metric_alarm.consumer_failure.arn
}

output "consumer_config_secret_arn" {
  description = "Secrets Manager secret ARN for consumer configuration"
  value       = aws_secretsmanager_secret.consumer_config.arn
}