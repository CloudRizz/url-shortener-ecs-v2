# Infrastructure Teardown Guide

This guide explains how to remove the AWS infrastructure deployed by the URL Shortener ECS project using GitHub Actions, the provided teardown scripts, or Terraform CLI.

> **Warning:** Destroying infrastructure is irreversible and may permanently delete application data. Review the Terraform destroy plan before proceeding.

## Prerequisites

- AWS CLI configured with appropriate permissions
- Terraform installed
- Access to the repository's GitHub Actions workflows
- Existing Terraform state accessible

## Option 1 — GitHub Actions

The recommended approach for destroying application infrastructure is the GitHub Actions Terraform destroy workflow.

1. Open the repository on GitHub.
2. Navigate to **Actions**.
3. Select the **Terraform Destroy** workflow.
4. Click **Run workflow** and select the appropriate branch.
5. Review the generated Terraform destruction plan.
6. Approve the destruction through the configured GitHub environment.
7. Confirm that the workflow completes successfully.

The workflow uses GitHub OIDC authentication, avoiding long-lived AWS access keys.

**Note:** This workflow destroys application infrastructure only. Bootstrap infrastructure must be removed separately.

## Option 2 — Local Teardown Scripts

To destroy both application and bootstrap infrastructure, run the complete teardown script from the repository root:

```bash
bash scripts/complete-teardown.sh
```

The script coordinates application infrastructure destruction, bootstrap teardown and a final resource audit.

To destroy only bootstrap resources after application infrastructure has been removed:

```bash
bash scripts/destroy-bootstrap.sh
```

To check for remaining project resources:

```bash
bash scripts/audit-shrnk-aws.sh
```

Review the scripts and their configuration before execution. Bootstrap teardown should only be performed after application infrastructure has been destroyed.

## Option 3 — Manual Terraform Teardown

### Destroy application infrastructure

Initialise Terraform:

```bash
terraform -chdir=infra/terraform/environments/dev init
```

Review the resources scheduled for deletion:

```bash
terraform -chdir=infra/terraform/environments/dev plan -destroy
```

Destroy the infrastructure:

```bash
terraform -chdir=infra/terraform/environments/dev destroy
```

Verify the application Terraform state is empty:

```bash
terraform -chdir=infra/terraform/environments/dev state list
```

### Destroy bootstrap infrastructure

Bootstrap resources include the remote Terraform state backend and GitHub Actions IAM/OIDC configuration.

After confirming the application infrastructure has been destroyed, run:

```bash
bash scripts/destroy-bootstrap.sh
```

The bootstrap Terraform configuration protects the state bucket against accidental deletion. Follow the bootstrap script's safeguards and review its destruction plan before proceeding.

## Verify Teardown

Run the AWS resource audit:

```bash
bash scripts/audit-shrnk-aws.sh
```

Review any remaining resources. AWS services may retain snapshots, logs, registered task definitions or historical resource references after the main infrastructure has been destroyed.

Check AWS Billing or Cost Explorer for any remaining charges.

## Teardown Script Reference

| Script | Purpose |
|---|---|
| `scripts/complete-teardown.sh` | Coordinates full application and bootstrap teardown |
| `scripts/destroy-bootstrap.sh` | Removes bootstrap Terraform infrastructure |
| `scripts/audit-shrnk-aws.sh` | Checks for remaining project resources |

## Redeployment

The infrastructure can be recreated using the Terraform configurations and deployment workflows included in this repository.

Deploy the bootstrap resources first, followed by the application infrastructure and application services.

Refer to [README.md](README.md) for project architecture and deployment instructions.