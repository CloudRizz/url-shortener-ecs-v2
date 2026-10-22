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

## 3. Redis Cache Integration and Reliability

**Test short code:** `959b153b`
**Cache strategy:** Cache-aside with a 300-second TTL

| Test | Result | Evidence |
|---|---|---|
| Cache miss and PostgreSQL fallback | PASS | [Screenshot](screenshots/redis/01-redis-cache-population.png) |
| Cache hit and TTL verification | PASS | [Screenshot](screenshots/redis/02-redis-cache-hit.png) |
| Redis outage and graceful fallback | PASS | [Screenshot](screenshots/redis/03-redis-failure-fallback.png) |
| Cache invalidation and repopulation | PASS | [Screenshot](screenshots/redis/04-redis-cache-invalidation.png) |

### Cache Behaviour

- Redis stores URL mappings using the `url:<short_id>` key format.
- Cache misses retrieve the destination URL from PostgreSQL.
- Retrieved URLs are cached with a configurable TTL (default 300 seconds).
- Cache hits resolve the URL without a database mapping lookup.
- Every successful redirect still increments the database click counter and publishes an SQS event.
- Saving a URL mapping invalidates its existing Redis cache entry.

### Redis Failure Recovery

**Scenario:** Redis was stopped while the API and PostgreSQL remained available.

**Verification:**
- API logged Redis connection failures.
- URL resolution fell back to PostgreSQL.
- The API continued returning HTTP 307 redirects.
- Redis was restarted and responded successfully to `PING`.

**Result:** Redis unavailability did not prevent URL redirects in the tested scenario.

### Cache Invalidation

**Scenario:** A stale Redis URL was inserted before submitting the original mapping again.

**Verification:**
- `POST /shorten` returned HTTP 200.
- Redis `EXISTS` returned `0`, confirming invalidation.
- The next redirect returned HTTP 307 with the correct destination.
- Redis was repopulated with the correct URL.

**Result:** Cache invalidation and repopulation validated.

**Limitation:** Cache invalidation is best-effort. If Redis is unavailable during an update, a stale entry may remain until its TTL expires.

## 4. Next Tests

- CI/CD and security checks
- Terraform validation
- AWS ECS deployment and monitoring

---

**Note:** All completed tests were performed locally using Docker Compose and LocalStack. AWS deployment testing remains pending.
