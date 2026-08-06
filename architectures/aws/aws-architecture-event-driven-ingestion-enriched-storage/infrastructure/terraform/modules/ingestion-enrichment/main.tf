data "aws_caller_identity" "current" {}

data "archive_file" "enrichment_lambda" {
  type        = "zip"
  source_dir  = var.enrichment_lambda_source_dir
  output_path = "${path.module}/.build/enrichment-lambda.zip"
}

resource "aws_dynamodb_table" "state" {
  name             = "${var.project_name}-${var.environment}-ingestion-state"
  billing_mode     = "PAY_PER_REQUEST"
  hash_key         = "pk"
  range_key        = "sk"
  stream_enabled   = true
  stream_view_type = "NEW_AND_OLD_IMAGES"

  attribute {
    name = "pk"
    type = "S"
  }

  attribute {
    name = "sk"
    type = "S"
  }

  attribute {
    name = "status"
    type = "S"
  }

  attribute {
    name = "tenant"
    type = "S"
  }

  global_secondary_index {
    name            = "StatusTenantIndex"
    hash_key        = "status"
    range_key       = "tenant"
    projection_type = "ALL"
  }

  ttl {
    attribute_name = "ttl"
    enabled        = true
  }

  point_in_time_recovery {
    enabled = var.pitr_enabled
  }

  server_side_encryption {
    enabled     = true
    kms_key_arn = var.kms_key_arn
  }

  tags = var.tags
}

resource "aws_sns_topic" "textract_completion" {
  name              = "${var.project_name}-${var.environment}-textract-completion"
  kms_master_key_id = "alias/${var.project_name}-${var.environment}-ingestion-key"

  tags = var.tags
}

resource "aws_sns_topic_policy" "textract_completion" {
  arn = aws_sns_topic.textract_completion.arn

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AllowTextractPublish"
        Effect = "Allow"
        Principal = {
          Service = "textract.amazonaws.com"
        }
        Action   = "SNS:Publish"
        Resource = aws_sns_topic.textract_completion.arn
      },
    ]
  })
}

resource "aws_cloudwatch_log_group" "enrichment_lambda" {
  name              = "/aws/lambda/${var.project_name}-${var.environment}-enrichment"
  retention_in_days = 14
  tags              = var.tags
}

resource "aws_lambda_function" "enrichment" {
  filename                       = data.archive_file.enrichment_lambda.output_path
  source_code_hash               = data.archive_file.enrichment_lambda.output_base64sha256
  function_name                  = "${var.project_name}-${var.environment}-enrichment"
  role                           = aws_iam_role.enrichment_lambda.arn
  handler                        = "index.handler"
  runtime                        = "nodejs18.x"
  architectures                  = ["arm64"]
  timeout                        = 300
  memory_size                    = 1024
  reserved_concurrent_executions = var.enrichment_concurrency_limit

  environment {
    variables = {
      LANDING_BUCKET                 = var.landing_bucket_id
      ENRICHED_PREFIX                = "enriched/"
      KMS_KEY_ID                     = var.kms_key_id
      ENRICHMENT_QUEUE_URL           = var.enrichment_queue_url
      STATE_TABLE_NAME               = aws_dynamodb_table.state.name
      CORRELATION_NS                 = var.project_name
      CONFIDENCE_THRESHOLD_CRITICAL  = var.confidence_threshold_critical
      CONFIDENCE_THRESHOLD_SECONDARY = var.confidence_threshold_secondary
      CONFIDENCE_THRESHOLD_LOW       = var.confidence_threshold_low
    }
  }

  vpc_config {
    subnet_ids         = var.private_subnet_ids
    security_group_ids = [aws_security_group.enrichment_lambda.id]
  }

  tags = var.tags
}

resource "aws_security_group" "enrichment_lambda" {
  name        = "${var.project_name}-${var.environment}-enrichment-lambda"
  description = "Security group for enrichment-tier Lambda functions"
  vpc_id      = var.vpc_id

  egress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = var.tags
}

resource "aws_iam_role" "enrichment_lambda" {
  name = "${var.project_name}-${var.environment}-enrichment-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Service = "lambda.amazonaws.com"
        }
        Action = "sts:AssumeRole"
      },
    ]
  })
  tags = var.tags
}

resource "aws_iam_policy" "enrichment_lambda" {
  name        = "${var.project_name}-${var.environment}-enrichment-policy"
  description = "Policy for enrichment Lambda"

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
        Sid    = "S3ReadWriteEvidence"
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:PutObject",
          "s3:PutObjectTagging",
        ]
        Resource = ["${var.landing_bucket_arn}/enriched/*", "${var.landing_bucket_arn}/landing/*"]
      },
      {
        Sid    = "TextractAccess"
        Effect = "Allow"
        Action = [
          "textract:AnalyzeDocument",
          "textract:StartDocumentAnalysis",
          "textract:GetDocumentAnalysis",
          "textract:DetectDocumentText",
          "textract:StartDocumentTextDetection",
        ]
        Resource = "*"
      },
      {
        Sid    = "ComprehendAccess"
        Effect = "Allow"
        Action = [
          "comprehend:DetectEntities",
          "comprehend:DetectPIIEntities",
          "comprehendmedical:DetectPHI",
          "comprehendmedical:DetectEntitiesV2",
        ]
        Resource = "*"
      },
      {
        Sid    = "SNSSubscribe"
        Effect = "Allow"
        Action = [
          "sns:Subscribe",
          "sns:ConfirmSubscription",
        ]
        Resource = [aws_sns_topic.textract_completion.arn]
      },
      {
        Sid    = "SQSSend"
        Effect = "Allow"
        Action = [
          "sqs:SendMessage",
        ]
        Resource = [var.enrichment_queue_arn]
      },
      {
        Sid    = "DynamoDBReadWrite"
        Effect = "Allow"
        Action = [
          "dynamodb:PutItem",
          "dynamodb:GetItem",
          "dynamodb:UpdateItem",
          "dynamodb:Query",
        ]
        Resource = [
          aws_dynamodb_table.state.arn,
          "${aws_dynamodb_table.state.arn}/index/*",
        ]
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

resource "aws_iam_role_policy_attachment" "enrichment_lambda" {
  role       = aws_iam_role.enrichment_lambda.name
  policy_arn = aws_iam_policy.enrichment_lambda.arn
}

resource "aws_iam_role_policy_attachment" "enrichment_lambda_vpc" {
  role       = aws_iam_role.enrichment_lambda.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
}

resource "aws_lambda_permission" "enrichment_sns" {
  statement_id  = "AllowSNSTopicInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.enrichment.function_name
  principal     = "sns.amazonaws.com"
  source_arn    = aws_sns_topic.textract_completion.arn
}

resource "aws_sns_topic_subscription" "enrichment_lambda" {
  topic_arn = aws_sns_topic.textract_completion.arn
  protocol  = "lambda"
  endpoint  = aws_lambda_function.enrichment.arn
}