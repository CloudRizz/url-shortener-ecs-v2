#!/usr/bin/env bash

# Shrnk Complete Infrastructure Teardown
#
# Application → Bootstrap → AWS Audit
#
# This script must be executed locally using authorised AWS
# credentials. It does not run automatically through CI/CD.

set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

APP="$ROOT/infra/terraform/environments/dev"
BOOTSTRAP="$ROOT/infra/terraform/bootstrap"

ACCOUNT="241533134898"
REGION="eu-west-2"

STATE_BUCKET="url-shortener-ecs-v2-tfstate-${ACCOUNT}"

echo "============================================"
echo "Shrnk Complete Infrastructure Teardown"
echo "============================================"

command -v terraform >/dev/null || {
  echo "ERROR: Terraform is not installed"
  exit 1
}

command -v aws >/dev/null || {
  echo "ERROR: AWS CLI is not installed"
  exit 1
}

[[ -f "$APP/backend.tf" ]] || {
  echo "ERROR: Application Terraform configuration missing"
  exit 1
}

[[ -f "$BOOTSTRAP/main.tf" ]] || {
  echo "ERROR: Bootstrap Terraform configuration missing"
  exit 1
}

[[ -f "$ROOT/scripts/destroy-bootstrap.sh" ]] || {
  echo "ERROR: Bootstrap teardown script missing"
  exit 1
}

[[ -f "$ROOT/scripts/audit-shrnk-aws.sh" ]] || {
  echo "ERROR: AWS audit script missing"
  exit 1
}

CURRENT_ACCOUNT="$(
  aws sts get-caller-identity \
    --query Account \
    --output text
)"

if [[ "$CURRENT_ACCOUNT" != "$ACCOUNT" ]]; then
  echo "ERROR: Incorrect AWS account"
  echo "Expected: $ACCOUNT"
  echo "Actual: $CURRENT_ACCOUNT"
  exit 1
fi

export AWS_REGION="$REGION"
export AWS_DEFAULT_REGION="$REGION"

echo
echo "AWS Account: $ACCOUNT"
echo "AWS Region:  $REGION"
echo
echo "WARNING: This process permanently destroys"
echo "Shrnk application and bootstrap infrastructure."
echo
echo "PostgreSQL data and analytics will be lost."
echo

read -r -p \
  "Type DESTROY-SHRNK-EVERYTHING to continue: " \
  CONFIRM

if [[ "$CONFIRM" != "DESTROY-SHRNK-EVERYTHING" ]]; then
  echo "Cancelled."
  exit 1
fi

# ============================================================
# Phase 1 - Application Teardown
# ============================================================

echo
echo "PHASE 1: Application Infrastructure"
echo

if ! aws s3api head-bucket \
  --bucket "$STATE_BUCKET" \
  --region "$REGION" >/dev/null 2>&1; then

  echo "ERROR: Remote Terraform state bucket unavailable."
  echo "Cannot safely verify application state."
  echo "Refusing to destroy bootstrap."
  exit 1
fi

terraform -chdir="$APP" init -input=false

terraform -chdir="$APP" plan \
  -destroy \
  -out=/tmp/shrnk-complete-app-destroy.tfplan

terraform -chdir="$APP" show \
  -no-color \
  /tmp/shrnk-complete-app-destroy.tfplan | tail -n 25

echo
read -r -p \
  "Type DESTROY-APPLICATION to apply the plan: " \
  APP_CONFIRM

if [[ "$APP_CONFIRM" != "DESTROY-APPLICATION" ]]; then
  echo "Cancelled."
  exit 1
fi

terraform -chdir="$APP" apply \
  -input=false \
  /tmp/shrnk-complete-app-destroy.tfplan

REMAINING="$(
  terraform -chdir="$APP" state list
)"

if [[ -n "$REMAINING" ]]; then
  echo "ERROR: Application Terraform state is not empty."
  printf '%s\n' "$REMAINING"
  exit 1
fi

echo "Application Terraform state is empty."

# ============================================================
# Phase 2 - Bootstrap Teardown
# ============================================================

echo
echo "PHASE 2: Bootstrap Infrastructure"
echo

# The companion bootstrap script must independently verify
# the application is destroyed, back up bootstrap state,
# and handle prevent_destroy / versioned state objects.

bash "$ROOT/scripts/destroy-bootstrap.sh"

# ============================================================
# Phase 3 - Final AWS Resource Audit
# ============================================================

echo
echo "PHASE 3: AWS Resource Audit"
echo

bash "$ROOT/scripts/audit-shrnk-aws.sh"

echo
echo "============================================"
echo "Complete teardown process finished."
echo "Review AWS Billing for delayed charges."
echo "============================================"
