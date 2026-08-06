data "aws_caller_identity" "current" {}

resource "aws_sqs_queue" "dlq" {
  name                       = "${var.project_name}-${var.environment}-enrichment-dlq"
  message_retention_seconds  = 1209600
  visibility_timeout_seconds = 30
  kms_master_key_id          = "alias/${var.project_name}-${var.environment}-ingestion-key"

  tags = var.tags
}

resource "aws_sqs_queue" "primary" {
  name                       = "${var.project_name}-${var.environment}-enrichment"
  delay_seconds              = 0
  max_message_size           = 262144
  message_retention_seconds  = 1209600
  receive_wait_time_seconds  = 20
  visibility_timeout_seconds = var.visibility_timeout_seconds
  kms_master_key_id          = "alias/${var.project_name}-${var.environment}-ingestion-key"

  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.dlq.arn
    maxReceiveCount     = var.max_receive_count
  })

  tags = var.tags
}

resource "aws_sqs_queue_policy" "primary" {
  queue_url = aws_sqs_queue.primary.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AllowEnrichmentLambdaSend"
        Effect = "Allow"
        Principal = {
          AWS = var.allowed_producer_arns
        }
        Action   = "sqs:SendMessage"
        Resource = aws_sqs_queue.primary.arn
      },
      {
        Sid    = "AllowFargateConsume"
        Effect = "Allow"
        Principal = {
          AWS = var.allowed_consumer_arns
        }
        Action = [
          "sqs:ReceiveMessage",
          "sqs:DeleteMessage",
          "sqs:ChangeMessageVisibility",
        ]
        Resource = aws_sqs_queue.primary.arn
      },
    ]
  })
}

resource "aws_cloudwatch_metric_alarm" "dlq_depth" {
  alarm_name          = "${var.project_name}-${var.environment}-enrichment-dlq-depth"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 1
  metric_name         = "ApproximateNumberOfMessagesVisible"
  namespace           = "AWS/SQS"
  period              = 300
  statistic           = "Sum"
  threshold           = 0
  alarm_description   = "Alarm when enrichment DLQ has any messages"
  alarm_actions       = var.alarm_actions

  dimensions = {
    QueueName = aws_sqs_queue.dlq.name
  }

  tags = var.tags
}