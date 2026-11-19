#!/usr/bin/env bash
# Shrnk complete teardown: application -> bootstrap -> final audit.
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP="$ROOT/infra/terraform/environments/dev"
BOOTSTRAP="$ROOT/infra/terraform/bootstrap"
ACCOUNT="241533134898"
REGION="eu-west-2"
STATE_BUCKET="url-shortener-ecs-v2-tfstate-${ACCOUNT}"
FAILURES=()
APP_SAFE=false

record_failure() {
  FAILURES+=("$1")
  printf '[FAILED] %s\n' "$1" >&2
}

for cmd in aws terraform python3; do
  command -v "$cmd" >/dev/null || { echo "ERROR: missing $cmd" >&2; exit 1; }
done
for file in "$APP/backend.tf" "$BOOTSTRAP/main.tf" \
  "$ROOT/scripts/destroy-bootstrap.sh" "$ROOT/scripts/audit-shrnk-aws.sh" \
  "$ROOT/scripts/empty-frontend-s3.sh"; do
  [[ -f "$file" ]] || { echo "ERROR: missing $file" >&2; exit 1; }
done

CURRENT_ACCOUNT="$(aws sts get-caller-identity --query Account --output text)"
[[ "$CURRENT_ACCOUNT" == "$ACCOUNT" ]] || {
  echo "ERROR: incorrect AWS account ($CURRENT_ACCOUNT; expected $ACCOUNT)" >&2
  exit 1
}
export AWS_REGION="$REGION" AWS_DEFAULT_REGION="$REGION"

printf '\nShrnk Complete Infrastructure Teardown\nAccount: %s  Region: %s\n' "$ACCOUNT" "$REGION"
echo 'WARNING: Permanently destroys Shrnk resources and data.'
read -r -p 'Type DESTROY-SHRNK-EVERYTHING to continue: ' CONFIRM
[[ "$CONFIRM" == 'DESTROY-SHRNK-EVERYTHING' ]] || { echo 'Cancelled.'; exit 1; }

# A 404 from HeadBucket means absent; other failures (including 403) are not absence.
# AWS CLI returns an error message containing the HTTP status code.
check_state_bucket() {
  local err rc
  if err="$(aws s3api head-bucket --bucket "$STATE_BUCKET" --region "$REGION" 2>&1)"; then
    return 0
  else
    rc=$?
  fi
  if [[ "$err" =~ \(404\) ]] || [[ "$err" =~ [[:space:]]404[[:space:]] ]] || [[ "$err" == *'Not Found'* ]]; then
    return 4
  fi
  printf 'State bucket check failed (exit %s): %s\n' "$rc" "$err" >&2
  return 2
}

# State verification is mandatory before proceeding to bootstrap.
check_app_state_empty() {
  local remaining
  if ! remaining="$(terraform -chdir="$APP" state list)"; then
    return 1
  fi
  if [[ -n "$remaining" ]]; then
    printf 'Application resources still in Terraform state:\n%s\n' "$remaining" >&2
    return 1
  fi
  return 0
}

# Local bootstrap state can be absent after a successful previous teardown.
# An unreadable or malformed state must not be interpreted as empty.
bootstrap_state_status() {
  python3 - "$BOOTSTRAP/terraform.tfstate" <<'PY'
import json, pathlib, sys
p = pathlib.Path(sys.argv[1])
if not p.exists():
    sys.exit(3)
try:
    state = json.loads(p.read_text())
    if not isinstance(state, dict) or not isinstance(state.get('resources'), list):
        raise ValueError('invalid Terraform state structure')
    resources = [r for r in state['resources'] if r.get('mode') == 'managed' and r.get('instances')]
except (OSError, ValueError, TypeError) as exc:
    print(f'Cannot validate bootstrap state: {exc}', file=sys.stderr)
    sys.exit(2)
sys.exit(1 if resources else 0)
PY
}

printf '\nPHASE 1: Application infrastructure\n'
bucket_status=0
check_state_bucket || bucket_status=$?
case "$bucket_status" in
  0)
    if terraform -chdir="$APP" init -input=false; then
      PLAN="$(mktemp "${TMPDIR:-/tmp}/shrnk-app-destroy.XXXXXXXX.tfplan")"
      trap 'rm -f "${PLAN:-}"' EXIT
      if terraform -chdir="$APP" plan -destroy -input=false -out="$PLAN"; then
        terraform -chdir="$APP" show -no-color "$PLAN" | tail -n 25 || true
        read -r -p 'Type DESTROY-APPLICATION to apply the plan: ' APP_CONFIRM
        if [[ "$APP_CONFIRM" == 'DESTROY-APPLICATION' ]]; then
          # Existing helper handles versioned frontend S3 objects before destroy.
          if bash "$ROOT/scripts/empty-frontend-s3.sh" "$PLAN" && \
             terraform -chdir="$APP" apply -input=false "$PLAN"; then
            if check_app_state_empty; then
              APP_SAFE=true
              echo '[OK] Application Terraform state empty.'
            else
              record_failure 'Application state is not empty or cannot be read.'
            fi
          else
            record_failure 'Application Terraform destroy failed.'
          fi
        else
          record_failure 'Application destroy not confirmed.'
        fi
      else
        record_failure 'Could not create application destroy plan.'
      fi
    else
      record_failure 'Could not initialise application Terraform.'
    fi
    ;;
  4)
    echo '[SKIP] Remote application state bucket already absent.'
    # No remote state is available: bootstrap destruction is forbidden until
    # an independent audit establishes no matching application resources.
    ;;
  *)
    record_failure 'Remote state bucket could not be verified (not a confirmed 404).'
    ;;
esac

printf '\nPHASE 2: Bootstrap infrastructure\n'
if [[ "$APP_SAFE" == true ]]; then
  bs=0
  bootstrap_state_status || bs=$?
  case "$bs" in
    0|3)
      echo '[SKIP] No managed bootstrap resources in local state.'
      ;;
    1)
      if bash "$ROOT/scripts/destroy-bootstrap.sh"; then
        echo '[OK] Bootstrap teardown command completed.'
      else
        record_failure 'Bootstrap teardown failed.'
      fi
      ;;
    *)
      record_failure 'Bootstrap state is unreadable or invalid.'
      ;;
  esac
else
  echo '[SKIP] Bootstrap deletion: application cleanup not yet verified.'
fi

printf '\nPHASE 3: Final AWS resource audit\n'
if bash "$ROOT/scripts/audit-shrnk-aws.sh"; then
  echo '[OK] Existing AWS resource audit passed.'
  # If the state bucket is gone, the audit gives a useful absence check, but
  # it cannot reconstruct state or prove that every untagged resource is gone.
  if [[ "$bucket_status" == 4 ]]; then
    bs=0
    bootstrap_state_status || bs=$?
    if [[ "$bs" == 0 || "$bs" == 3 ]]; then
      APP_SAFE=true
      echo '[SKIP] Application and bootstrap previously destroyed (audit clean).'
    else
      record_failure 'Remote state absent but bootstrap state is not verified empty.'
    fi
  fi
else
  record_failure 'Final AWS audit found resources or encountered an error.'
fi

printf '\n============================================\n'
if [[ "$APP_SAFE" == true && ${#FAILURES[@]} -eq 0 ]]; then
  echo 'RESULT: SUCCESS — no project resources found by configured audit.'
  echo 'Review AWS Billing for delayed charges.'
else
  echo 'RESULT: INCOMPLETE'
  for failure in "${FAILURES[@]}"; do printf ' - %s\n' "$failure"; done
  [[ "$APP_SAFE" == true ]] || echo ' - Application absence could not be fully established.'
  exit 1
fi
