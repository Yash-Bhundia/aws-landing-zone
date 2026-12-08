data "aws_caller_identity" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  trail_arn  = "arn:aws:cloudtrail:eu-north-1:${local.account_id}:trail/landing-zone"
}

# The bucket we'll make unsafe on purpose
resource "aws_s3_bucket" "demo" {
  bucket        = "landing-zone-demo-${local.account_id}"
  force_destroy = true
}

resource "aws_s3_bucket_public_access_block" "demo" {
  bucket                  = aws_s3_bucket.demo.id
  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = true
  restrict_public_buckets = true
}

# CloudTrail: records changes made in the account
resource "aws_s3_bucket" "trail" {
  bucket        = "landing-zone-trail-${local.account_id}"
  force_destroy = true
}

resource "aws_s3_bucket_public_access_block" "trail" {
  bucket                  = aws_s3_bucket.trail.id
  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_policy" "trail" {
  bucket = aws_s3_bucket.trail.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect    = "Allow"
        Principal = { Service = "cloudtrail.amazonaws.com" }
        Action    = "s3:GetBucketAcl"
        Resource  = aws_s3_bucket.trail.arn
        Condition = { StringEquals = { "aws:SourceArn" = local.trail_arn } }
      },
      {
        Effect    = "Allow"
        Principal = { Service = "cloudtrail.amazonaws.com" }
        Action    = "s3:PutObject"
        Resource  = "${aws_s3_bucket.trail.arn}/AWSLogs/${local.account_id}/*"
        Condition = {
          StringEquals = {
            "aws:SourceArn" = local.trail_arn
            "s3:x-amz-acl"  = "bucket-owner-full-control"
          }
        }
      }
    ]
  })
}

resource "aws_cloudtrail" "main" {
  name                       = "landing-zone"
  s3_bucket_name             = aws_s3_bucket.trail.id
  enable_log_file_validation = true
  depends_on                 = [aws_s3_bucket_policy.trail]
}

# Lambda: the function that fixes the bucket
data "archive_file" "remediate" {
  type        = "zip"
  source_file = "${path.module}/remediate.py"
  output_path = "${path.module}/.terraform/remediate.zip"
}

resource "aws_cloudwatch_log_group" "remediate" {
  #checkov:skip=CKV_AWS_158:Uses default AWS encryption to avoid the cost of a custom key
  name              = "/aws/lambda/landing-zone-remediate"
  retention_in_days = 365
}

resource "aws_iam_role" "remediate" {
  name = "landing-zone-remediate"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "lambda.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy" "remediate" {
  name = "fix-public-buckets"
  role = aws_iam_role.remediate.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["s3:GetBucketPublicAccessBlock", "s3:PutBucketPublicAccessBlock"]
        Resource = "arn:aws:s3:::landing-zone-*"
      },
      {
        Effect   = "Allow"
        Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
        Resource = "${aws_cloudwatch_log_group.remediate.arn}:*"
      }
    ]
  })
}

resource "aws_lambda_function" "remediate" {
  function_name    = "landing-zone-remediate"
  role             = aws_iam_role.remediate.arn
  runtime          = "python3.13"
  handler          = "remediate.handler"
  filename         = data.archive_file.remediate.output_path
  source_code_hash = data.archive_file.remediate.output_base64sha256
  timeout          = 30
  depends_on       = [aws_cloudwatch_log_group.remediate]
}

# EventBridge: runs the function when bucket protection changes
resource "aws_cloudwatch_event_rule" "public_bucket" {
  name = "landing-zone-public-bucket"

  event_pattern = jsonencode({
    source        = ["aws.s3"]
    "detail-type" = ["AWS API Call via CloudTrail"]
    detail = {
      eventSource       = ["s3.amazonaws.com"]
      eventName         = ["PutBucketPublicAccessBlock", "DeleteBucketPublicAccessBlock"]
      requestParameters = { bucketName = [{ prefix = "landing-zone-" }] }
    }
  })
}

resource "aws_cloudwatch_event_target" "remediate" {
  rule = aws_cloudwatch_event_rule.public_bucket.name
  arn  = aws_lambda_function.remediate.arn
}

resource "aws_lambda_permission" "eventbridge" {
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.remediate.function_name
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.public_bucket.arn
}