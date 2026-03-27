provider "aws" {
  region = "ap-northeast-1"
}

# =============================================================
# SQS Queue
# =============================================================

resource "aws_sqs_queue" "sample-env-sqs" {
  name                       = "sample-${var.environment}-queue"
  visibility_timeout_seconds = 1200
  max_message_size           = 2048
  message_retention_seconds  = 86400

  tags = {
    environment = var.environment
  }
}

# =============================================================
# IAM Role for Lambda
# =============================================================

data "aws_iam_policy" "lambda-basic-execution" {
  name = "AWSLambdaBasicExecutionRole"
}

resource "aws_iam_role" "sample-env-lambda-role" {
  name = "sample-${var.environment}-lambda-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "lambda.amazonaws.com"
        }
      }
    ]
  })
}

resource "aws_iam_policy" "sample-env-lambda-sqs-policy" {
  name = "sample-${var.environment}-lambda-sqs-policy"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "sqs:ReceiveMessage",
          "sqs:DeleteMessage",
          "sqs:GetQueueAttributes"
        ]
        Resource = aws_sqs_queue.sample-env-sqs.arn
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "sample-env-lambda-basic-attachment" {
  role       = aws_iam_role.sample-env-lambda-role.name
  policy_arn = data.aws_iam_policy.lambda-basic-execution.arn
}

resource "aws_iam_role_policy_attachment" "sample-env-lambda-sqs-attachment" {
  role       = aws_iam_role.sample-env-lambda-role.name
  policy_arn = aws_iam_policy.sample-env-lambda-sqs-policy.arn
}

# =============================================================
# Lambda Function
# =============================================================

# Zip the source code for Lambda deployment
data "archive_file" "lambda-placeholder" {
  type        = "zip"
  source_file = "${path.module}/src/handler.py"
  output_path = "${path.module}/lambda.zip"
}

resource "aws_lambda_function" "sample-env-lambda" {
  filename         = data.archive_file.lambda-placeholder.output_path
  source_code_hash = data.archive_file.lambda-placeholder.output_base64sha256
  function_name = "sample-${var.environment}-lambda"
  role          = aws_iam_role.sample-env-lambda-role.arn
  handler       = "handler.handler"
  runtime       = "python3.11"
  memory_size   = 1024
  package_type  = "Zip"
  timeout       = 30

  tags = {
    environment = var.environment
  }
}

# =============================================================
# SQS -> Lambda Trigger
# =============================================================

resource "aws_lambda_event_source_mapping" "sample-env-sqs-trigger" {
  event_source_arn = aws_sqs_queue.sample-env-sqs.arn
  function_name    = aws_lambda_function.sample-env-lambda.arn
  batch_size       = 1
  enabled          = true
}
