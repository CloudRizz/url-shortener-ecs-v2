#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
BOOT="$ROOT/infra/terraform/bootstrap"
DEV="$ROOT/infra/terraform/environments/dev"
BUCKET=url-shortener-ecs-v2-tfstate-241533134898
ACCOUNT=241533134898
REGION=eu-west-2

[[ "$(aws sts get-caller-identity --query Account --output text)" == "$ACCOUNT" ]] || { echo 'ERROR: Wrong AWS account'; exit 1; }
[[ "$(aws configure get region || :)" == "$REGION" ]] || echo 'NOTE: AWS CLI default region differs; Terraform explicitly uses eu-west-2.'

# Refuse bootstrap destruction unless the application state is empty.
terraform -chdir="$DEV" init -input=false >/dev/null
terraform -chdir="$DEV" state pull | python3 -c '
import json,sys
s=json.load(sys.stdin)
r=[x["type"]+"."+x["name"] for x in s.get("resources",[]) if x.get("mode")=="managed"]
if r:
 print("STOP: application Terraform still manages",len(r),"resources. Examples:",r[:8]);sys.exit(1)
print("Application remote Terraform state: no managed resources")'

terraform -chdir="$BOOT" init -input=false >/dev/null
[[ -s "$BOOT/terraform.tfstate" ]] || { echo 'ERROR: bootstrap state missing'; exit 1; }
# Preserve state securely, locally, outside the repository.
BACKUP="$HOME/.local/share/shrnk-bootstrap-state-backups/$(date -u +%Y%m%dT%H%M%SZ)"
install -d -m 700 "$BACKUP"
install -m 600 "$BOOT/terraform.tfstate" "$BACKUP/terraform.tfstate"
echo "Local state backup: $BACKUP/terraform.tfstate (contains secrets; protect it)"

echo 'WARNING: This will remove the GitHub OIDC provider, project IAM roles and Terraform state bucket.'
echo 'Check that NO other GitHub repositories depend on this OIDC provider.'
read -r -p 'Type DELETE-BOOTSTRAP to generate a destroy plan: ' response
[[ "$response" == 'DELETE-BOOTSTRAP' ]] || exit 1

# State bucket is intentionally protected during normal operation. Only remove
# protection in the working tree for this explicit final cleanup.
ORIGINAL="$BACKUP/main.tf"
cp "$BOOT/main.tf" "$ORIGINAL"
restore() { cp "$ORIGINAL" "$BOOT/main.tf"; }
trap restore EXIT
python3 - "$BOOT/main.tf" <<'PY'
from pathlib import Path
import sys
p=Path(sys.argv[1]); s=p.read_text()
old='''  lifecycle {
    prevent_destroy = true
  }'''
if s.count(old)!=1: raise SystemExit('ERROR: expected one protected state bucket lifecycle block')
s=s.replace(old,'  force_destroy = true',1)
p.write_text(s)
PY
terraform -chdir="$BOOT" fmt >/dev/null
terraform -chdir="$BOOT" validate
PLAN="$BACKUP/bootstrap-destroy.tfplan"
terraform -chdir="$BOOT" plan -destroy -input=false -out="$PLAN"
terraform -chdir="$BOOT" show -no-color "$PLAN" | tail -n 35
read -r -p 'Type APPLY-BOOTSTRAP-DESTROY to permanently delete these resources: ' response
[[ "$response" == 'APPLY-BOOTSTRAP-DESTROY' ]] || exit 1
terraform -chdir="$BOOT" apply -input=false "$PLAN"
echo 'Bootstrap Terraform destroy finished; running project resource audit.'
"$ROOT/scripts/audit-shrnk-aws.sh"
