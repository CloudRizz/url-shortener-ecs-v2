# Shrnk — Complete Teardown & Redeployment Guide

## Overview

Shrnk is a fully disposable AWS ECS Fargate project.

The goal is to support the following lifecycle:

Bootstrap → Deploy → Test → Destroy → Redeploy

All project-specific AWS resources should be removed after testing
to avoid ongoing infrastructure charges.

AWS Account: 241533134898
Region: eu-west-2

IMPORTANT: Never delete the shared twrz.co.uk Route 53 hosted zone.

---

## 1. Infrastructure Architecture

### Application Infrastructure

Terraform directory:

infra/terraform/environments/dev

Resources include:

- ECS Fargate cluster and three application services
- Python FastAPI URL shortener
- Go SQS click-processing worker
- Go analytics API
- Application Load Balancer
- AWS WAF
- RDS PostgreSQL
- ElastiCache Redis
- Amazon SQS and dead-letter queue
- ECR container repositories
- VPC, subnets, security groups and endpoints
- React frontend hosted using S3 and CloudFront
- Route 53 application DNS records
- ACM certificates
- CloudWatch logging and monitoring

Terraform state is stored remotely in S3.

### Bootstrap Infrastructure

Terraform directory:

infra/terraform/bootstrap

Resources include:

- Terraform remote state S3 bucket
- GitHub Actions OIDC provider
- GitHub deployment IAM role
- GitHub infrastructure teardown IAM role
- Supporting IAM policies

Bootstrap uses local Terraform state.

The bootstrap state bucket normally has:

    lifecycle {
      prevent_destroy = true
    }

This protection must be retained in the committed configuration
for future deployments.

---

## 2. Application Teardown — GitHub Actions

Workflow:

.github/workflows/terraform-destroy.yml

The workflow is manually triggered using workflow_dispatch.

Expected process:

1. Verify the AWS account and region.
2. Initialise the remote Terraform backend.
3. Generate a Terraform destruction plan.
4. Review and approve destruction.
5. Destroy frontend and backend infrastructure.
6. Verify the application Terraform state is empty.

The workflow must not run concurrently with application deployment.

### Known Issue: Versioned Frontend S3 Bucket

During the November 2026 teardown, the GitHub Actions workflow
failed with BucketNotEmpty.

Terraform had destroyed almost all resources, but five object
versions remained in the frontend S3 bucket.

Recovery:

1. Identify the exact frontend bucket.
2. List object versions and delete markers.
3. Delete remaining versions and markers.
4. Rerun Terraform destruction.
5. Verify Terraform state is empty.

A future workflow must handle versioned S3 objects automatically.

NOTE: force_destroy=true must be effective in Terraform state before
destruction. Merely changing configuration immediately before a
destroy plan may not update the stored resource attribute.

---

## 3. Bootstrap Teardown — Local

Bootstrap must be destroyed only after application teardown
is confirmed successful.

The bootstrap state bucket contains the remote application state.

Never delete this bucket while the application is still managed
through it.

Bootstrap teardown process:

1. Confirm the correct AWS account.
2. Verify application Terraform state is empty.
3. Back up local bootstrap Terraform state securely.
4. Temporarily remove prevent_destroy protection.
5. Enable force_destroy for the disposable state bucket.
6. Generate and review the bootstrap destroy plan.
7. Apply the reviewed plan.
8. Verify that the remote state S3 bucket no longer exists.
9. Restore normal bootstrap protection in the source code.

The normal Git configuration must preserve prevent_destroy=true.

---

## 4. Complete Teardown

Script:

    scripts/complete-teardown.sh

This orchestrates:

Application Terraform destroy
        |
        v
Application state verification
        |
        v
Bootstrap Terraform teardown
        |
        v
Final AWS resource audit

Run locally:

    bash scripts/complete-teardown.sh

The script requires explicit confirmation before destruction.

Do not run the complete script if application or bootstrap
resources must be preserved.

---

## 5. Final AWS Resource Audit

Audit script:

    scripts/audit-shrnk-aws.sh

Execute:

    bash scripts/audit-shrnk-aws.sh

Verify relevant AWS services, including:

- ECS clusters, services and task definitions
- ECR repositories
- EC2 networking and VPC endpoints
- RDS instances and snapshots
- ElastiCache
- Load balancers
- S3 buckets
- CloudFront
- SQS
- AWS WAF
- Secrets Manager
- IAM roles and OIDC providers
- CloudWatch
- ACM certificates
- Route 53 application records

Note: AWS Resource Groups Tagging API may return
historical ARNs for deleted resources.

Always verify findings against the relevant live AWS APIs.

Inactive ECS task definitions may remain registered without
incurring independent compute charges.

The audit does not guarantee zero AWS charges.

Check AWS Billing and Cost Explorer for delayed charges,
retained storage and any unrelated resources.

---

## 6. Redeploy Shrnk From Scratch

### Phase 1 — Bootstrap

Verify AWS credentials:

    aws sts get-caller-identity

Restore the protected bootstrap bucket configuration.

Initialise bootstrap:

    terraform -chdir=infra/terraform/bootstrap init

Review and deploy:

    terraform -chdir=infra/terraform/bootstrap plan
    terraform -chdir=infra/terraform/bootstrap apply

This creates the S3 Terraform state bucket and GitHub OIDC roles.

### Phase 2 — Application Infrastructure

Initialise the remote backend:

    terraform -chdir=infra/terraform/environments/dev init -reconfigure

Review infrastructure:

    terraform -chdir=infra/terraform/environments/dev plan

Deploy infrastructure:

    terraform -chdir=infra/terraform/environments/dev apply

### Phase 3 — Deploy Application

Use GitHub Actions:

- ECS backend deployment workflow
- React frontend deployment workflow

Verify GitHub OIDC authentication and required environment settings.

### Phase 4 — End-to-End Verification

Confirm:

- ECS services healthy
- FastAPI health endpoint responds
- URL shortening works
- Short links redirect with HTTP 307
- SQS worker processes click events
- PostgreSQL records analytics
- Go analytics API responds with authenticated requests
- React interface displays URL statistics
- HTTPS and application DNS function correctly

Fresh deployments have an empty PostgreSQL database
and newly generated secrets.

---

## 7. Teardown Results — 19 November 2026

Application Terraform teardown:

- Initial GitHub Actions attempt failed on versioned S3 objects.
- Remaining versions were removed manually.
- Terraform destroy then completed successfully.
- Application Terraform state was confirmed empty.

Bootstrap teardown:

- 14 resources destroyed.
- GitHub OIDC and project IAM roles deleted.
- Remote Terraform state bucket deleted.
- S3 HeadBucket returned 404.

Final AWS audit:

- Direct service checks found no matching running infrastructure.
- AWS Tagging API returned historical project ARNs.
- ECS cluster was INACTIVE with zero running tasks.
- Twelve ACTIVE task-definition revisions were identified
  for separate deregistration.

AWS billing verification remains a separate check.

---

## 8. Security & Operational Considerations

- No long-lived AWS keys are stored in GitHub Actions.
- Infrastructure deployment and destruction use OIDC.
- Bootstrap should be destroyed locally using authorised AWS credentials.
- Never commit Terraform state files or saved plans.
- Never expose Secrets Manager values.
- Never delete shared Route 53 hosted zones.
- Review Terraform destroy plans before applying.
- Keep the bootstrap state bucket protected during normal operation.
- Preserve the GitHub repository, screenshots and documentation.

The project is designed to be recreated through infrastructure
as code rather than maintained as permanently running infrastructure.
