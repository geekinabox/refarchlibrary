data "aws_caller_identity" "current" {}

data "archive_file" "presigned_url_lambda" {
  type        = "zip"
  source_dir  = var.presigned_url_lambda_source_dir
  output_path = "${path.module}/.build/presigned-url-lambda.zip"
}

data "archive_file" "validation_lambda" {
  type        = "zip"
  source_dir  = var.validation_lambda_source_dir
  output_path = "${path.module}/.build/validation-lambda.zip"
}

resource "aws_cloudwatch_log_group" "presigned_url_lambda" {
  name              = "/aws/lambda/${var.project_name}-${var.environment}-presigned-url"
  retention_in_days = 14
  tags              = var.tags
}

resource "aws_lambda_function" "presigned_url" {
  filename         = data.archive_file.presigned_url_lambda.output_path
  source_code_hash = data.archive_file.presigned_url_lambda.output_base64sha256
  function_name    = "${var.project_name}-${var.environment}-presigned-url"
  role             = aws_iam_role.presigned_url_lambda.arn
  handler          = "index.handler"
  runtime          = "nodejs18.x"
  architectures    = ["arm64"]
  timeout          = 30
  memory_size      = 512

  environment {
    variables = {
      BUCKET_NAME    = var.landing_bucket_id
      KMS_KEY_ID     = var.kms_key_id
      CORRELATION_NS = var.project_name
    }
  }

  vpc_config {
    subnet_ids         = var.private_subnet_ids
    security_group_ids = [aws_security_group.lambda.id]
  }

  tags = var.tags
}

resource "aws_security_group" "lambda" {
  name        = "${var.project_name}-${var.environment}-ingress-lambda"
  description = "Security group for ingress-tier Lambda functions"
  vpc_id      = var.vpc_id

  egress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = var.tags
}

resource "aws_iam_role" "presigned_url_lambda" {
  name = "${var.project_name}-${var.environment}-presigned-url-role"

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

resource "aws_iam_policy" "presigned_url_lambda" {
  name        = "${var.project_name}-${var.environment}-presigned-url-policy"
  description = "Policy for presigned URL generation Lambda"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "KMSGenerateDataKey"
        Effect = "Allow"
        Action = [
          "kms:GenerateDataKey",
          "kms:Decrypt",
        ]
        Resource = [var.kms_key_arn]
      },
      {
        Sid    = "S3PutObject"
        Effect = "Allow"
        Action = [
          "s3:PutObject",
          "s3:GetObject",
        ]
        Resource = ["${var.landing_bucket_arn}/*"]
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

resource "aws_iam_role_policy_attachment" "presigned_url_lambda" {
  role       = aws_iam_role.presigned_url_lambda.name
  policy_arn = aws_iam_policy.presigned_url_lambda.arn
}

resource "aws_iam_role_policy_attachment" "presigned_url_lambda_vpc" {
  role       = aws_iam_role.presigned_url_lambda.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
}

resource "aws_lambda_function_url" "presigned_url" {
  function_name      = aws_lambda_function.presigned_url.function_name
  authorization_type = "AWS_IAM"
  cors {
    allow_origins = ["*"]
    allow_methods = ["POST"]
    allow_headers = ["content-type"]
    max_age       = 3600
  }
}

resource "aws_cloudwatch_log_group" "validation_lambda" {
  name              = "/aws/lambda/${var.project_name}-${var.environment}-validation"
  retention_in_days = 14
  tags              = var.tags
}

resource "aws_lambda_function" "validation" {
  filename                       = data.archive_file.validation_lambda.output_path
  source_code_hash               = data.archive_file.validation_lambda.output_base64sha256
  function_name                  = "${var.project_name}-${var.environment}-validation"
  role                           = aws_iam_role.validation_lambda.arn
  handler                        = "index.handler"
  runtime                        = "nodejs18.x"
  architectures                  = ["arm64"]
  timeout                        = 60
  memory_size                    = 512
  reserved_concurrent_executions = var.validation_concurrency_limit

  environment {
    variables = {
      LANDING_BUCKET         = var.landing_bucket_id
      KMS_KEY_ID             = var.kms_key_id
      STATE_TABLE_NAME       = var.state_table_name
      ENRICHMENT_QUEUE_URL   = var.enrichment_queue_url
      TEXTRACT_SNS_TOPIC_ARN = var.textract_sns_topic_arn
      CORRELATION_NS         = var.project_name
    }
  }

  vpc_config {
    subnet_ids         = var.private_subnet_ids
    security_group_ids = [aws_security_group.lambda.id]
  }

  tags = var.tags
}

resource "aws_iam_role" "validation_lambda" {
  name = "${var.project_name}-${var.environment}-validation-role"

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

resource "aws_iam_policy" "validation_lambda" {
  name        = "${var.project_name}-${var.environment}-validation-policy"
  description = "Policy for validation Lambda"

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
        Sid    = "S3ReadWriteAll"
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:PutObject",
          "s3:PutObjectTagging",
          "s3:CopyObject",
          "s3:HeadObject",
        ]
        Resource = ["${var.landing_bucket_arn}/*"]
      },
      {
        Sid    = "DynamoDBWriteReceived"
        Effect = "Allow"
        Action = [
          "dynamodb:PutItem",
          "dynamodb:GetItem",
        ]
        Resource = ["${var.state_table_arn}"]
      },
      {
        Sid    = "TextractAccess"
        Effect = "Allow"
        Action = [
          "textract:AnalyzeDocument",
          "textract:StartDocumentAnalysis",
          "textract:GetDocumentAnalysis",
          "textract:DetectDocumentText",
        ]
        Resource = "*"
      },
      {
        Sid    = "ComprehendAccess"
        Effect = "Allow"
        Action = [
          "comprehend:DetectPIIEntities",
          "comprehendmedical:DetectPHI",
        ]
        Resource = "*"
      },
      {
        Sid    = "SNSAccess"
        Effect = "Allow"
        Action = [
          "sns:ListTopics",
          "sns:GetTopicAttributes",
        ]
        Resource = [var.textract_sns_topic_arn]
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

resource "aws_iam_role_policy_attachment" "validation_lambda" {
  role       = aws_iam_role.validation_lambda.name
  policy_arn = aws_iam_policy.validation_lambda.arn
}

resource "aws_iam_role_policy_attachment" "validation_lambda_vpc" {
  role       = aws_iam_role.validation_lambda.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
}

resource "aws_lambda_permission" "validation_eventbridge" {
  statement_id  = "AllowEventBridgeInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.validation.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.s3_object_created.arn
}

resource "aws_cloudwatch_event_bus" "ingestion" {
  name = "${var.project_name}-${var.environment}-ingestion"
  tags = var.tags
}

resource "aws_cloudwatch_event_archive" "ingestion" {
  name             = "${var.project_name}-${var.environment}-ingestion-archive"
  event_source_arn = aws_cloudwatch_event_bus.ingestion.arn
  retention_days   = 90
}

resource "aws_cloudwatch_event_rule" "s3_object_created" {
  name           = "${var.project_name}-${var.environment}-s3-object-created"
  event_bus_name = aws_cloudwatch_event_bus.ingestion.name
  description    = "Capture S3 ObjectCreated events from the landing bucket"

  event_pattern = jsonencode({
    source      = ["aws.s3"]
    detail-type = ["Object Created"]
    detail = {
      bucket = {
        name = [var.landing_bucket_id]
      }
      object = {
        key = [{
          prefix = "landing/"
        }]
      }
    }
  })
}

resource "aws_cloudwatch_event_rule" "quarantine_oversized" {
  name           = "${var.project_name}-${var.environment}-quarantine-oversized"
  event_bus_name = aws_cloudwatch_event_bus.ingestion.name
  description    = "Quarantine objects exceeding size limit"

  event_pattern = jsonencode({
    source      = ["aws.s3"]
    detail-type = ["Object Created"]
    detail = {
      bucket = {
        name = [var.landing_bucket_id]
      }
      object = {
        key = [{
          prefix = "landing/"
        }]
        size = [{
          numeric = [">", var.max_object_size_bytes]
        }]
      }
    }
  })
}

resource "aws_cloudwatch_event_target" "validation_lambda" {
  rule           = aws_cloudwatch_event_rule.s3_object_created.name
  event_bus_name = aws_cloudwatch_event_bus.ingestion.name
  arn            = aws_lambda_function.validation.arn
  target_id      = "ValidationLambda"
}

resource "aws_cloudwatch_event_target" "quarantine_lambda" {
  rule           = aws_cloudwatch_event_rule.quarantine_oversized.name
  event_bus_name = aws_cloudwatch_event_bus.ingestion.name
  arn            = aws_lambda_function.validation.arn
  target_id      = "QuarantineLambda"

  input_transformer {
    input_paths = {
      bucket = "$.detail.bucket.name"
      key    = "$.detail.object.key"
    }
    input_template = <<EOF
{
  "bucket": <bucket>,
  "key": <key>,
  "quarantine": true
}
EOF
  }
}

resource "aws_s3_bucket_notification" "landing_to_custom_bus" {
  bucket      = var.landing_bucket_id
  eventbridge = true
}

resource "aws_lambda_permission" "presigned_url_apigw" {
  statement_id  = "AllowAPIGatewayInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.presigned_url.function_name
  principal     = "apigateway.amazonaws.com"
}