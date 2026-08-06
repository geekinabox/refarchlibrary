data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

locals {
  queue_name = reverse(split("/", var.enrichment_queue_url))[0]
}

resource "aws_ecs_cluster" "processing" {
  name = "${var.project_name}-${var.environment}-processing"

  setting {
    name  = "containerInsights"
    value = "enabled"
  }

  tags = var.tags
}

resource "aws_cloudwatch_log_group" "consumer" {
  name              = "/ecs/${var.project_name}-${var.environment}-processing-consumer"
  retention_in_days = 14
  tags              = var.tags
}

resource "aws_secretsmanager_secret" "consumer_config" {
  name                    = "${var.project_name}-${var.environment}-consumer-config"
  description             = "Business configuration and workflow references for the processing consumer"
  kms_key_id              = var.kms_key_id
  recovery_window_in_days = var.secret_recovery_window
  tags                    = var.tags
}

resource "aws_secretsmanager_secret_version" "consumer_config" {
  secret_id = aws_secretsmanager_secret.consumer_config.id
  secret_string = jsonencode({
    A2I_FLOW_DEFINITION_ARN        = var.a2i_flow_definition_arn
    CONFIDENCE_THRESHOLD_CRITICAL  = var.confidence_threshold_critical
    CONFIDENCE_THRESHOLD_SECONDARY = var.confidence_threshold_secondary
    CONFIDENCE_THRESHOLD_LOW       = var.confidence_threshold_low
  })
}

resource "aws_ecs_task_definition" "consumer" {
  family                   = "${var.project_name}-${var.environment}-processing-consumer"
  execution_role_arn       = aws_iam_role.consumer_execution.arn
  task_role_arn            = aws_iam_role.consumer_task.arn
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = var.consumer_cpu
  memory                   = var.consumer_memory

  ephemeral_storage {
    size_in_gib = var.consumer_ephemeral_storage_gb
  }

  container_definitions = jsonencode([
    {
      name                   = "consumer"
      image                  = var.container_image
      essential              = true
      cpu                    = var.consumer_cpu
      memory                 = var.consumer_memory
      memoryReservation      = var.consumer_memory
      user                   = "nobody"
      readonlyRootFilesystem = true

      linuxParameters = {
        initProcessEnabled = true
      }

      environment = [
        { name = "LANDING_BUCKET", value = var.landing_bucket_id },
        { name = "ENRICHED_PREFIX", value = "enriched/" },
        { name = "ENRICHMENT_QUEUE_URL", value = var.enrichment_queue_url },
        { name = "STATE_TABLE_NAME", value = var.state_table_name },
        { name = "EVENT_BUS_NAME", value = var.event_bus_name },
        { name = "KMS_KEY_ID", value = var.kms_key_id },
        { name = "CORRELATION_NS", value = var.project_name },
      ]

      secrets = [
        {
          name      = "CONFIDENCE_THRESHOLD_CRITICAL"
          valueFrom = "${aws_secretsmanager_secret.consumer_config.arn}:CONFIDENCE_THRESHOLD_CRITICAL::"
        },
        {
          name      = "CONFIDENCE_THRESHOLD_SECONDARY"
          valueFrom = "${aws_secretsmanager_secret.consumer_config.arn}:CONFIDENCE_THRESHOLD_SECONDARY::"
        },
        {
          name      = "CONFIDENCE_THRESHOLD_LOW"
          valueFrom = "${aws_secretsmanager_secret.consumer_config.arn}:CONFIDENCE_THRESHOLD_LOW::"
        },
        {
          name      = "A2I_FLOW_DEFINITION_ARN"
          valueFrom = "${aws_secretsmanager_secret.consumer_config.arn}:A2I_FLOW_DEFINITION_ARN::"
        },
      ]

      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = aws_cloudwatch_log_group.consumer.name
          "awslogs-region"        = data.aws_region.current.region
          "awslogs-stream-prefix" = "consumer"
        }
      }

      stopTimeout = 120
    },
  ])

  tags = var.tags
}

resource "aws_ecs_service" "consumer" {
  name            = "${var.project_name}-${var.environment}-processing-consumer"
  cluster         = aws_ecs_cluster.processing.id
  task_definition = aws_ecs_task_definition.consumer.arn
  desired_count   = var.consumer_min_capacity
  launch_type     = "FARGATE"
  propagate_tags  = "SERVICE"

  network_configuration {
    subnets          = var.private_subnet_ids
    security_groups  = [aws_security_group.consumer.id]
    assign_public_ip = false
  }

  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  deployment_minimum_healthy_percent = 50
  deployment_maximum_percent         = 200

  lifecycle {
    ignore_changes = [desired_count]
  }

  tags = var.tags
}

resource "aws_appautoscaling_target" "consumer" {
  max_capacity       = var.consumer_max_capacity
  min_capacity       = var.consumer_min_capacity
  resource_id        = "service/${aws_ecs_cluster.processing.name}/${aws_ecs_service.consumer.name}"
  scalable_dimension = "ecs:service:DesiredCount"
  service_namespace  = "ecs"
}

resource "aws_appautoscaling_policy" "consumer_backlog" {
  name               = "${var.project_name}-${var.environment}-consumer-backlog-per-task"
  policy_type        = "TargetTrackingScaling"
  resource_id        = aws_appautoscaling_target.consumer.resource_id
  scalable_dimension = aws_appautoscaling_target.consumer.scalable_dimension
  service_namespace  = aws_appautoscaling_target.consumer.service_namespace

  target_tracking_scaling_policy_configuration {
    target_value       = 100
    scale_in_cooldown  = 300
    scale_out_cooldown = 60

    customized_metric_specification {
      metrics {
        label       = "GetQueueAttributes"
        id          = "m1"
        return_data = false

        metric_stat {
          metric {
            namespace   = "AWS/SQS"
            metric_name = "ApproximateNumberOfMessagesVisible"

            dimensions {
              name  = "QueueName"
              value = local.queue_name
            }
          }
          stat = "Sum"
        }
      }

      metrics {
        label       = "RunningTaskCount"
        id          = "m2"
        return_data = false

        metric_stat {
          metric {
            namespace   = "ECS/ContainerInsights"
            metric_name = "RunningTaskCount"

            dimensions {
              name  = "ClusterName"
              value = aws_ecs_cluster.processing.name
            }

            dimensions {
              name  = "ServiceName"
              value = aws_ecs_service.consumer.name
            }
          }
          stat = "Average"
        }
      }

      metrics {
        label       = "BacklogPerTask"
        id          = "e1"
        expression  = "IF(m2 > 0, m1 / m2, 0)"
        return_data = true
      }
    }
  }
}

resource "aws_security_group" "consumer" {
  name        = "${var.project_name}-${var.environment}-consumer"
  description = "Security group for Fargate consumer tasks"
  vpc_id      = var.vpc_id

  egress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = var.tags
}

resource "aws_iam_role" "consumer_execution" {
  name = "${var.project_name}-${var.environment}-consumer-exec-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Service = "ecs-tasks.amazonaws.com"
        }
        Action = "sts:AssumeRole"
      },
    ]
  })

  tags = var.tags
}

resource "aws_iam_role" "consumer_task" {
  name = "${var.project_name}-${var.environment}-consumer-task-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Service = "ecs-tasks.amazonaws.com"
        }
        Action = "sts:AssumeRole"
      },
    ]
  })

  tags = var.tags
}

resource "aws_iam_policy" "consumer_execution" {
  name        = "${var.project_name}-${var.environment}-consumer-exec-policy"
  description = "Policy for Fargate consumer execution role (ECR pull, CloudWatch logs, Secrets Manager)"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "ECRPull"
        Effect = "Allow"
        Action = [
          "ecr:GetAuthorizationToken",
          "ecr:BatchCheckLayerAvailability",
          "ecr:GetDownloadUrlForLayer",
          "ecr:BatchGetImage",
        ]
        Resource = ["*"]
      },
      {
        Sid    = "CloudWatchLogs"
        Effect = "Allow"
        Action = [
          "logs:CreateLogStream",
          "logs:PutLogEvents",
        ]
        Resource = ["${aws_cloudwatch_log_group.consumer.arn}:*"]
      },
      {
        Sid    = "SecretsManager"
        Effect = "Allow"
        Action = [
          "secretsmanager:GetSecretValue",
        ]
        Resource = [aws_secretsmanager_secret.consumer_config.arn]
      },
    ]
  })
}

resource "aws_iam_policy" "consumer_task" {
  name        = "${var.project_name}-${var.environment}-consumer-task-policy"
  description = "Policy for Fargate consumer task role"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "KMSDecrypt"
        Effect = "Allow"
        Action = [
          "kms:Decrypt",
          "kms:GenerateDataKey",
        ]
        Resource = [var.kms_key_arn]
      },
      {
        Sid    = "SQSReceiveDelete"
        Effect = "Allow"
        Action = [
          "sqs:ReceiveMessage",
          "sqs:DeleteMessage",
          "sqs:ChangeMessageVisibility",
          "sqs:GetQueueAttributes",
          "sqs:GetQueueUrl",
        ]
        Resource = [var.enrichment_queue_arn]
      },
      {
        Sid    = "S3ReadNormalized"
        Effect = "Allow"
        Action = [
          "s3:GetObject",
        ]
        Resource = ["${var.landing_bucket_arn}/enriched/*"]
      },
      {
        Sid    = "DynamoDBCRUD"
        Effect = "Allow"
        Action = [
          "dynamodb:PutItem",
          "dynamodb:GetItem",
          "dynamodb:UpdateItem",
          "dynamodb:Query",
          "dynamodb:DeleteItem",
        ]
        Resource = [
          var.state_table_arn,
          "${var.state_table_arn}/index/*",
        ]
      },
      {
        Sid    = "EventBridgePutEvents"
        Effect = "Allow"
        Action = [
          "events:PutEvents",
        ]
        Resource = [var.event_bus_arn]
      },
      {
        Sid    = "CloudWatchLogs"
        Effect = "Allow"
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents",
        ]
        Resource = ["*"]
      },
    ]
  })
}

resource "aws_iam_role_policy_attachment" "consumer_execution_main" {
  role       = aws_iam_role.consumer_execution.name
  policy_arn = aws_iam_policy.consumer_execution.arn
}

resource "aws_iam_role_policy_attachment" "consumer_task_main" {
  role       = aws_iam_role.consumer_task.name
  policy_arn = aws_iam_policy.consumer_task.arn
}

resource "aws_iam_role_policy_attachment" "consumer_execution_vpc" {
  role       = aws_iam_role.consumer_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

resource "aws_cloudwatch_metric_alarm" "message_age" {
  alarm_name          = "${var.project_name}-${var.environment}-consumer-message-age"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "ApproximateAgeOfOldestMessage"
  namespace           = "AWS/SQS"
  period              = 300
  statistic           = "Maximum"
  threshold           = 600
  alarm_description   = "Alarm when oldest message in the enrichment queue exceeds 600 seconds (SLA breach)"
  alarm_actions       = var.alarm_actions

  dimensions = {
    QueueName = local.queue_name
  }

  tags = var.tags
}

resource "aws_cloudwatch_metric_alarm" "auto_accept_rate" {
  alarm_name          = "${var.project_name}-${var.environment}-consumer-auto-accept-rate"
  comparison_operator = "LessThanThreshold"
  evaluation_periods  = 3
  metric_name         = "AutoAcceptRate"
  namespace           = "EDIES/Processing"
  period              = 300
  statistic           = "Average"
  threshold           = 0.5
  alarm_description   = "Alarm when the auto-accept rate drops below 50% over 15 minutes (possible AI degradation)"
  alarm_actions       = var.alarm_actions

  tags = var.tags
}

resource "aws_cloudwatch_metric_alarm" "consumer_failure" {
  alarm_name          = "${var.project_name}-${var.environment}-consumer-failure-count"
  comparison_operator = "GreaterThanThreshold"
  evaluation_periods  = 2
  metric_name         = "StoppedTaskCount"
  namespace           = "ECS/ContainerInsights"
  period              = 300
  statistic           = "Sum"
  threshold           = 1
  alarm_description   = "Alarm when Fargate consumer tasks stop unexpectedly"
  alarm_actions       = var.alarm_actions

  dimensions = {
    ClusterName = aws_ecs_cluster.processing.name
    ServiceName = aws_ecs_service.consumer.name
  }

  tags = var.tags
}