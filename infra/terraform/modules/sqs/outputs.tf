
# Main queue URL used by the Python API to publish messages
# and the Go worker to receive and delete messages.
output "queue_url" {
  description = "URL of the main SQS queue"
  value       = aws_sqs_queue.main.url
}

# Main queue ARN used for least-privilege IAM policies.
output "queue_arn" {
  description = "ARN of the main SQS queue"
  value       = aws_sqs_queue.main.arn
}

# Dead-letter queue URL used for troubleshooting
# and controlled message redrive operations.
output "dlq_url" {
  description = "URL of the dead-letter queue"
  value       = aws_sqs_queue.dlq.url
}

# Dead-letter queue ARN used for IAM and monitoring.
output "dlq_arn" {
  description = "ARN of the dead-letter queue"
  value       = aws_sqs_queue.dlq.arn
}
