#!/bin/bash
set -euo pipefail

REGION="eu-west-2"

# Create the dead-letter queue
DLQ_URL=$(awslocal sqs create-queue \
  --queue-name click-events-dlq \
  --region "$REGION" \
  --query QueueUrl \
  --output text)

# Retrieve the DLQ ARN
DLQ_ARN=$(awslocal sqs get-queue-attributes \
  --queue-url "$DLQ_URL" \
  --attribute-names QueueArn \
  --region "$REGION" \
  --query 'Attributes.QueueArn' \
  --output text)

# Build the SQS attributes as valid JSON
QUEUE_ATTRIBUTES=$(DLQ_ARN="$DLQ_ARN" python3 -c '
import json
import os

redrive_policy = {
    "deadLetterTargetArn": os.environ["DLQ_ARN"],
    "maxReceiveCount": "3"
}

print(json.dumps({
    "VisibilityTimeout": "30",
    "RedrivePolicy": json.dumps(redrive_policy)
}))
')

# Create the main queue with its dead-letter policy
awslocal sqs create-queue \
  --queue-name click-events \
  --region "$REGION" \
  --attributes "$QUEUE_ATTRIBUTES"

echo "SQS queues initialized successfully"
