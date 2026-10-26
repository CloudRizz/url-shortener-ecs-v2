
# Dead-letter queue (DLQ) for messages that repeatedly fail.
# Failed messages are retained for investigation and recovery.
resource "aws_sqs_queue" "dlq" {
  name = "${var.project_name}-${var.environment}-dlq"

  # Retain failed messages for 14 days by default.
  message_retention_seconds = var.dlq_retention_seconds

  # Encrypt messages at rest using SQS-managed encryption.
  # No customer-managed KMS key is required.
  sqs_managed_sse_enabled = true

  tags = {
    Name = "${var.project_name}-${var.environment}-dlq"
  }
}

# Main queue consumed by the Go worker running on ECS Fargate.
resource "aws_sqs_queue" "main" {
  name = "${var.project_name}-${var.environment}-queue"

  # Prevent another worker from receiving a message
  # while the current worker is processing it.
  visibility_timeout_seconds = var.visibility_timeout_seconds

  # Retain unprocessed messages for four days by default.
  message_retention_seconds = var.message_retention_seconds

  # Encrypt messages at rest using SQS-managed encryption.
  sqs_managed_sse_enabled = true

  # Move repeatedly failing messages into the DLQ.
  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.dlq.arn
    maxReceiveCount     = var.max_receive_count
  })

  tags = {
    Name = "${var.project_name}-${var.environment}-queue"
  }
}

# Only allow our main queue to use this dead-letter queue.
# Prevents unrelated SQS queues from sending messages to it.
resource "aws_sqs_queue_redrive_allow_policy" "dlq" {
  queue_url = aws_sqs_queue.dlq.id

  redrive_allow_policy = jsonencode({
    redrivePermission = "byQueue"
    sourceQueueArns = [
      aws_sqs_queue.main.arn
    ]
  })
}
