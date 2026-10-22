# URL Shortener ECS V2 — Test Evidence

## Test Environment

**Date:** 22 October 2026  
**Environment:** Local Docker Compose  
**Services:** FastAPI, Go Worker, Go Dashboard, PostgreSQL, Redis, LocalStack

These tests validate the local application, not an AWS ECS deployment.

## End-to-End Integration Tests

**Test short code:** `d096d9c4`  
**Destination:** `https://www.example.com/ecs-v2-evidence`

| ID | Test | Result | Screenshot |
|---|---|---|---|
| INT-01 | Six Docker services running | PASS | [Evidence](screenshots/integration/01-compose-services-running.png) |
| INT-02 | SQS and dead-letter queue initialized | PASS | [Evidence](screenshots/integration/02-sqs-queues-initialized.png) |
| INT-03 | API health and database connectivity | PASS | [Evidence](screenshots/integration/03-api-health.png) |
| INT-04 | Shortened URL creation | PASS | [Evidence](screenshots/integration/04-url-created.png) |
| INT-05 | HTTP 307 redirect | PASS | [Evidence](screenshots/integration/05-url-redirect-307.png) |
| INT-06 | SQS event processed by Go Worker | PASS | [Evidence](screenshots/integration/06-worker-sqs-processing.png) |
| INT-07 | Click event persisted in PostgreSQL | PASS | [Evidence](screenshots/integration/07-postgres-click-event.png) |
| INT-08 | Dashboard reports one click | PASS | [Evidence](screenshots/integration/08-dashboard-analytics.png) |

## Verified Results

- API health returned HTTP 200.
- URL creation returned HTTP 200.
- Redirect returned HTTP 307 with the correct destination.
- Go Worker processed the click event at 12:39:51 UTC.
- PostgreSQL stored one matching event at 12:39:50 UTC.
- Dashboard reported `total_clicks=1` and one hourly click.

## Known Issue

**LocalStack startup readiness:** The Go Worker initially received an `AWS.SimpleQueueService.NonExistentQueue` error before the SQS queue was initialized.

The Worker subsequently recovered and processed the event.

**Status:** Open — startup dependency handling requires investigation.

## Reliability Testing

Pending additional evidence documentation.

## AWS Deployment Testing

Not yet performed.