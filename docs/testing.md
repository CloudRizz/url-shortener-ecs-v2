# URL Shortener ECS V2 — Testing

**Environment:** Local Docker Compose + LocalStack
**Date:** 22 October 2026

## 1. End-to-End Integration Tests

**Test URL:** `https://www.example.com/ecs-v2-evidence`
**Short code:** `d096d9c4`

| Test | Result | Evidence |
|---|---|---|
| Six Docker services running | PASS | [Screenshot](screenshots/integration/01-compose-services-running.png) |
| SQS and DLQ initialized | PASS | [Screenshot](screenshots/integration/02-sqs-queues-initialized.png) |
| API health and PostgreSQL connectivity | PASS | [Screenshot](screenshots/integration/03-api-health.png) |
| Short URL creation | PASS | [Screenshot](screenshots/integration/04-url-created.png) |
| HTTP 307 redirect | PASS | [Screenshot](screenshots/integration/05-url-redirect-307.png) |
| Worker processes SQS event | PASS | [Screenshot](screenshots/integration/06-worker-sqs-processing.png) |
| PostgreSQL stores click event | PASS | [Screenshot](screenshots/integration/07-postgres-click-event.png) |
| Dashboard reports matching analytics | PASS | [Screenshot](screenshots/integration/08-dashboard-analytics.png) |

**Result:** Complete local application flow validated.

FastAPI → SQS → Go Worker → PostgreSQL → Dashboard

## 2. Reliability Tests

| Test | Result | Evidence |
|---|---|---|
| LocalStack startup readiness | PASS | [Screenshot](screenshots/reliability/01-localstack-readiness.png) |
| Worker clean startup | PASS | [Screenshot](screenshots/reliability/02-worker-clean-startup.png) |
| Worker idempotency | PASS | Screenshot pending |
| SQS retry and DLQ handling | PASS | Screenshot pending |
| PostgreSQL outage detection | PASS | [Screenshot](screenshots/reliability/04-postgres-failure.png) |
| DLQ redrive after database recovery | PASS | [Screenshot](screenshots/reliability/05-dlq-redrive.png) |
| Event persistence after recovery | PASS | [Screenshot](screenshots/reliability/03-postgres-recovery.png) |

### Startup Issue Resolved

**Issue:** Worker attempted to poll SQS before LocalStack had initialized the queue.

**Fix:** Added a LocalStack initialization health check and `service_healthy` dependencies in Docker Compose.

**Verification:** Controlled restart completed without the previous `NonExistentQueue` error.

### PostgreSQL Failure Recovery

**Scenario:** PostgreSQL was stopped while the Go Worker and LocalStack remained running.

**Verification:**
- Worker reported a database connection failure.
- SQS retried the event and moved it to the DLQ.
- PostgreSQL was restarted and one DLQ message was successfully redriven.
- The original event was recovered and stored exactly once.

**Test short code:** `959b153b`

**Result:** No event loss or duplicate database records in the tested recovery scenario. Recovery required manual DLQ redrive.

## 3. Next Tests

- Redis caching
- CI/CD and security checks
- Terraform validation
- AWS ECS deployment and monitoring

---

**Note:** All completed tests were performed locally using Docker Compose and LocalStack. AWS deployment testing remains pending.
