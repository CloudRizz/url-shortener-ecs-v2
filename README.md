<div align="center">

# Shrnk - AWS ECS URL Shortener & Analytics Platform

**A production-style, multi-service URL shortener engineered on AWS with Terraform, ECS Fargate, secure CI/CD and observable failure recovery.**

[Architecture](#architecture) · [Decisions](#architecture-decisions--trade-offs) · [What Broke](#what-broke--how-it-was-fixed) · [Run It](#running-the-project) · [Cost & Security](#cost--security) · [Evidence](#deployment--test-evidence)

</div>

> **Project status — built, deployed, tested and decommissioned.** Shrnk was deployed to AWS, its application and analytics flow were demonstrated, and the cloud resources were subsequently removed to prevent ongoing charges. The public repository preserves the application, Terraform, pipelines and evidence. This is **not** a currently hosted demo.

## Project at a Glance
![Project At A Glance](docs/screenshots/aws/project-at-a-glance-url.png)

### The application in action

![Shrnk React URL shortener frontend](docs/screenshots/integration/shrnk-live-frontend.png)

*The deployed React frontend, preserved as evidence after the AWS environment was decommissioned.*

## Architecture

![Shrnk Architecture](docs/screenshots/aws/Shrnk-URL-Shortener-Architecture.png)

### Request and analytics flow

1. A user submits a destination URL through React. CloudFront forwards `POST /shorten` to FastAPI.
2. The API creates a deterministic short code, writes its mapping to PostgreSQL and invalidates any stale Redis cache entry.
3. A visitor requests `/s/{short_id}`. FastAPI checks Redis first, falls back to PostgreSQL when needed, and returns an HTTP **307 redirect**.
4. The API records a click count and publishes click metadata to SQS.
5. The Go worker polls SQS and stores analytics in PostgreSQL. Failed events can be retried and sent to a dead-letter queue.
6. The Go dashboard exposes analytics using its own database credentials. The React interface also uses the public `/stats/{short_id}` API for per-link information.

### Main components

| Component | Responsibility |
|---|---|
| FastAPI (`app/`) | URL creation, redirects, cache interaction, link statistics and click-event publishing |
| Go worker (`services/worker/`) | Asynchronous SQS consumption and PostgreSQL analytics writes |
| Go dashboard (`services/dashboard/`) | Authenticated analytics service, with read-only database permissions |
| React frontend (`frontend/`) | Public link creation and analytics UI |
| PostgreSQL + Redis | Durable records and cache-aside redirect lookups |
| SQS + DLQ | Decoupled, retriable analytics processing |
| Terraform (`infra/terraform/`) | Bootstrap and modular application infrastructure |
| GitHub Actions (`.github/workflows/`) | Validation, security scanning, deployments and controlled destruction |

## Architecture Decisions & Trade-offs

The project deliberately documents **why** technologies were selected, rather than treating every AWS service as an automatic best practice.

| Choice | Alternative | Why this choice / cost of the decision |
|---|---|---|
| **ECS Fargate** | ECS on EC2 or EKS | Avoids host and Kubernetes control-plane management; gives less host-level control and retains per-task charges. |
| **RDS PostgreSQL** | DynamoDB | Existing application and reporting requirements fit a relational schema, SQL analytics and service-specific database roles. RDS needs connection-pool sizing, patching and capacity planning. |
| **ElastiCache Redis** | PostgreSQL-only lookup | Cache-aside reduces repeated mapping reads. Adds another service, expense and cache invalidation edge cases. |
| **SQS + Go worker** | Analytics in the HTTP request | Decouples click processing and supports retries/DLQ. Analytics becomes eventually consistent, and consumers must be idempotent. |
| **Private ECS without NAT** | NAT gateway | Reduces broad outbound access and avoids NAT hourly fees. Requires deliberate ECR, S3, SQS, Secrets Manager and logging endpoint coverage; VPC endpoints still cost money. |
| **React on S3 + CloudFront** | Frontend on ECS | Keeps static delivery separate from container compute, with private bucket access through Origin Access Control; adds CDN and cache-management complexity. |
| **GitHub Actions OIDC** | Stored AWS access keys | Short-lived AWS credentials scoped to repository and GitHub environments; requires careful IAM trust policies and approvals. |
| **Modular Terraform** | One large root configuration | More maintainable infrastructure boundaries and outputs, in exchange for more module interface management. |

The development environment is **not presented as a fully production-hardened reference deployment**. For example, some customer-managed KMS, CloudFront WAF/logging and resilience options were intentionally deferred; exemptions are documented beside the Terraform resources.

## What Broke & How It Was Fixed

These are real engineering lessons from implementation and test evidence, not hypothetical incident examples.

### 1. SQS worker started before LocalStack created queues

- **Symptom:** The worker encountered `NonExistentQueue` during local startup.
- **Cause:** Container startup did not guarantee the LocalStack initialization script had finished.
- **Fix:** Added a readiness health check and `service_healthy` dependency in Docker Compose.
- **Validation:** Controlled restart completed successfully. [Testing evidence](docs/testing.md#startup-issue-resolved).

### 2. PostgreSQL outage and SQS redrive

- **Scenario:** PostgreSQL was intentionally stopped while the worker and SQS emulator remained available.
- **Observed behaviour:** Database writes failed; the event was retried and moved to the DLQ.
- **Recovery:** PostgreSQL was restored and the event was **manually redriven**.
- **Validation:** The tested event was persisted once, without duplicate rows. This is a demonstrated recovery scenario, **not** a claim of automatic DLQ redrive. [Evidence](docs/testing.md#postgresql-failure-recovery).

### 3. Redis unavailability and cache invalidation

- **Scenario:** Redis was stopped and, separately, a stale cached mapping was injected.
- **Behaviour:** Redirects continued through PostgreSQL fallback. Cache entries were invalidated and repopulated during the update scenario.
- **Limitation:** Invalidating a key is best-effort; a Redis outage during an update can leave a stale entry until its **300-second default TTL** expires.
- **Validation:** [Cache and failure tests](docs/testing.md#3-redis-cache-integration-and-reliability).

### 4. Versioned S3 blocked automated Terraform destruction

- **Symptom:** GitHub Actions destroy failed with `BucketNotEmpty` for the versioned frontend bucket.
- **Cause:** Retained object versions and delete markers complicated bucket removal.
- **Fix:** Introduced [`scripts/empty-frontend-s3.sh`](scripts/empty-frontend-s3.sh) into the approved Terraform destroy workflow to empty the **specific bucket identified by the saved destroy plan** before apply.
- **Validation:** The updated CI and security workflows passed. **A new live destroy using this revised helper has not been performed** because infrastructure had already been removed.

### 5. Re-running teardown after the state backend was removed

- **Symptom:** A repeated teardown stopped because the deleted Terraform state bucket could not be found.
- **Fix:** The current [`scripts/complete-teardown.sh`](scripts/complete-teardown.sh) distinguishes a confirmed S3 `404` from permissions/other errors, skips verified-absent phases and always performs the configured final resource audit.
- **Safety:** It does not simply ignore failures or destroy bootstrap when application cleanup is unverified. A successful code update does **not** substitute for testing every partial-failure path.

## Running the Project

### Local development (Docker Compose + LocalStack)

Prerequisites: Docker Engine, Docker Compose and Git. The local Compose configuration starts **six services**: PostgreSQL, Redis, LocalStack, API, worker and dashboard. LocalStack creates SQS queues automatically.

```bash
git clone https://github.com/CloudRizz/url-shortener-ecs-v2.git
cd url-shortener-ecs-v2

# Required by docker-compose.yml for the local analytics dashboard.
# Choose your own local value; do not commit it.
read -rsp 'Local dashboard API key: ' DASHBOARD_API_KEY && echo
export DASHBOARD_API_KEY

docker compose config
docker compose up --build -d
docker compose ps
```

**Local endpoints:** FastAPI `http://localhost:8080/healthz`, dashboard port `8081`; LocalStack gateway `http://localhost:4566`.

Run the React development frontend separately (Node.js required):

```bash
cd frontend
npm ci
npm run dev
```

Vite proxies `/shorten` and `/stats` to the local FastAPI service. The frontend uses `VITE_PUBLIC_SHORT_URL_BASE` for displaying public short links; see [`frontend/.env.example`](frontend/.env.example). Use the local API URL when developing locally.

To shut down:

```bash
# From repository root
docker compose down
# docker compose down -v  # Also removes local PostgreSQL data
```

**Security note:** Values such as `localdev` and LocalStack's `test` AWS credentials in `docker-compose.yml` are local-only test credentials. **Never reuse them for deployed AWS infrastructure.**

### Provisioning and deployment to AWS

The original environment was configured for the project's AWS account, `eu-west-2` and `*.shrnk.twrz.co.uk`. **Do not run these steps against a different account without reviewing account-specific ARNs, DNS, variables and OIDC trust policies.** The existing AWS environment has been destroyed.

Deployment order:

1. Review Terraform bootstrap (`infra/terraform/bootstrap/`) and provision the S3 remote backend and GitHub OIDC roles.
2. Configure the GitHub `dev` environment and required deployment variables, then deploy application Terraform from `infra/terraform/environments/dev/`.
3. Run [**CD - Deploy to ECS**](.github/workflows/deploy.yml) to build four images (API, worker, dashboard and one-off database initialization), push immutable commit-SHA tags to ECR, initialize the database when required and deploy the three ECS services.
4. Run [**CD - Deploy React Frontend**](.github/workflows/frontend-deploy.yml) to build and publish static assets to S3 and invalidate CloudFront.
5. Verify ECS task and ALB target health, API redirect behaviour, worker processing and dashboard data before declaring deployment healthy.

Typical Terraform validation commands:

```bash
terraform -chdir=infra/terraform/bootstrap init
terraform -chdir=infra/terraform/bootstrap validate

terraform -chdir=infra/terraform/environments/dev init
terraform -chdir=infra/terraform/environments/dev validate
terraform -chdir=infra/terraform/environments/dev plan
```

These commands **do not by themselves complete a first deployment**; see the workflows and the repository's environment-specific configuration.

### Merge-to-deployment workflow & rollback

![CI/CD Pipeline](docs/screenshots/cicd/CI-CD-pipeline.png)

The ECS deploy workflow is **manually triggered** (`workflow_dispatch`), not automatically launched by every merge. ECS is configured with a rolling deployment minimum healthy percentage of **100%**, maximum of **200%**, and a deployment circuit breaker with rollback enabled. The workflow waits for steady state and verifies the expected task-definition revision so a rollback is not mistaken for a successful release. See [rollback screenshots](docs/screenshots/reliability/ecs-automatic-rollback.png) and [workflow implementation](.github/workflows/deploy.yml).

### Controlled teardown

See **[TEARDOWN.md](TEARDOWN.md)** before deleting anything. The order is **application resources → bootstrap/state resources → AWS audit**. GitHub's approved destroy workflow handles application infrastructure; local teardown scripts cover the complete lifecycle.

```bash
# Destructive: verify AWS account and understand the prompts first.
bash scripts/complete-teardown.sh

# Read-only discovery after cleanup.
bash scripts/audit-shrnk-aws.sh
```

The completed project's post-teardown audit returned **zero matches/errors among its configured checks**. This is not a guarantee that every possible untagged resource or delayed AWS charge is absent. The latest repeat-teardown and versioned-S3 improvements still require a new live lifecycle test for full verification.

## Cost & Security

### Cost model

No monthly bill or workload-adjusted price is claimed without supporting usage data. The main cost drivers would be:

| Resource | Cost considerations |
|---|---|
| ECS Fargate | Task CPU/memory and hours running; initial deployment uses three long-running application services |
| RDS PostgreSQL / ElastiCache | Instance class, storage and uptime; significant fixed development costs |
| ALB + WAF | Load balancer hours/capacity, requests and WAF protections |
| VPC endpoints | Interface endpoint hours and data processing; avoiding NAT is **not** equivalent to free networking |
| CloudFront + S3 | Static distribution traffic, requests and retained object versions |
| CloudWatch, ECR, SQS | Log ingestion/retention, container image storage and messaging |

To reproduce a defensible estimate, use the actual task sizes, DB/cache classes, endpoint inventory, AZ count and traffic expectations in the [AWS Pricing Calculator](https://calculator.aws/). **The final cost control was to decommission the environment.**

### Security controls & intentional limitations

| Area | Implementation |
|---|---|
| GitHub-to-AWS authentication | Scoped OIDC federation; no long-lived AWS deployment access keys in GitHub workflows |
| Secret handling | AWS Secrets Manager and injected ECS secrets; database logins provisioned by a one-off initialization task |
| Database least privilege | Separate API, worker and read-only dashboard database credentials and SQL grants; [permissions documentation](docs/security/database-permissions.md) |
| Container hardening | Multi-stage builds, non-root runtime users and restricted root filesystems where configured |
| Network boundaries | Private ECS, controlled ALB ingress, service-specific security groups, no NAT and private service endpoints |
| Edge | CloudFront private S3 access via OAC, HTTPS ALB and regional ALB WAF |
| Pipeline gates | Terraform validation, Python/Go tests, Checkov, Gitleaks and Trivy |
| Destruction | Account confirmation, approved destroy plan, protected Terraform state and post-teardown audit |

**Scope of hardening:** CloudFront WAF and access logging, some customer-managed KMS encryption, multi-region failover and other production controls were intentionally deferred in this cost-constrained development project. Review the documented Checkov suppressions before treating the design as a production baseline.

## Deployment & Test Evidence

The screenshots are committed to the repository so the project remains reviewable without a running AWS environment.

| Evidence | Result |
|---|---|
| [Frontend running on AWS](docs/screenshots/integration/shrnk-live-frontend.png) | Public URL shortener interface |
| [Frontend link analytics](docs/screenshots/integration/shrnk-live-frontend-analytics.png) | Analytics UI |
| [ECS services healthy](docs/screenshots/aws/ecs-services-healthy.png) | Container services in AWS |
| [ECS deployment workflow](docs/screenshots/cicd/ecs-deployment-success.png) | Deployment pipeline evidence |
| [End-to-end URL creation](docs/screenshots/integration/04-url-created.png) | API creates short link |
| [Redirect response](docs/screenshots/integration/05-url-redirect-307.png) | HTTP 307 |
| [SQS worker processing](docs/screenshots/integration/06-worker-sqs-processing.png) | Click event consumed |
| [Dashboard analytics](docs/screenshots/integration/08-dashboard-analytics.png) | Analytics persisted and retrieved |
| [Redis failover](docs/screenshots/redis/03-redis-failure-fallback.png) | PostgreSQL fallback during Redis outage |
| [PostgreSQL recovery](docs/screenshots/reliability/03-postgres-recovery.png) | Event recovery and persistence |
| [Automatic ECS rollback](docs/screenshots/reliability/ecs-automatic-rollback.png) | ECS recovery evidence |
| [Authenticated dashboard](docs/screenshots/integration/dashboard-authenticated-analytics.png) | Analytics access control |

**Detailed test record:** [`docs/testing.md`](docs/testing.md) documents the 22 October 2026 **local** integration and failure-injection tests. It predates the subsequent AWS deployment, so its "AWS deployment pending" note describes the status **at the time of those tests**.

### Practical engineering lessons

- **Provisioning is only half the job:** teardown, versioned storage and state recovery need just as much design attention.
- **A clean pipeline is not an end-to-end deployment test:** distinguish static checks, local integration tests and AWS deployment evidence.
- **Retries need observability and an explicit recovery path:** SQS/DLQ was validated through controlled failure and manual redrive.
- **A cache must be disposable:** graceful PostgreSQL fallback matters more than treating Redis as the source of truth.
- **Private networking is an engineering constraint:** removing NAT requires carefully designed endpoints, DNS and security groups.

