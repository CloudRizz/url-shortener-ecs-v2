#!/usr/bin/env bash
set -Eeuo pipefail

PLAN_FILE="${1:?Usage: empty-frontend-s3.sh <destroy.tfplan>}"

command -v terraform >/dev/null
command -v aws >/dev/null
command -v python3 >/dev/null

test -f "$PLAN_FILE"

# Identify the frontend bucket from the approved Terraform destroy plan.
# Refuse to delete anything if the expected resource cannot be identified.
BUCKET="$(
  terraform show -json "$PLAN_FILE" | python3 -c '
import json
import re
import sys

plan = json.load(sys.stdin)
matches = []

for resource in plan.get("resource_changes", []):
    address = resource.get("address", "")
    change = resource.get("change", {})

    if (
        resource.get("type") == "aws_s3_bucket"
        and address.endswith("aws_s3_bucket.frontend")
        and change.get("actions") == ["delete"]
    ):
        bucket = (change.get("before") or {}).get("bucket")
        if bucket:
            matches.append(bucket)

if len(matches) != 1:
    sys.exit("Expected exactly one frontend S3 bucket in destroy plan")

bucket = matches[0]

if not re.fullmatch(r"[a-z0-9][a-z0-9.-]*-frontend-[a-z0-9-]+", bucket):
    sys.exit("Unexpected frontend bucket name")

print(bucket)
'
)"

echo "Cleaning frontend bucket: $BUCKET"

BUCKET="$BUCKET" python3 - <<'PY'
import json
import os
import subprocess
import tempfile

bucket = os.environ["BUCKET"]
total = 0

def aws(*args):
    result = subprocess.run(
        ["aws", "s3api", *args, "--output", "json"],
        check=True,
        capture_output=True,
        text=True,
    )
    return json.loads(result.stdout)

while True:
    page = aws(
        "list-object-versions",
        "--bucket", bucket,
        "--max-keys", "1000",
        "--no-paginate",
    )

    objects = [
        {"Key": item["Key"], "VersionId": item["VersionId"]}
        for group in ("Versions", "DeleteMarkers")
        for item in page.get(group, [])
    ]

    if not objects:
        break

    with tempfile.NamedTemporaryFile(
        mode="w", suffix=".json", delete=False
    ) as file:
        json.dump({"Objects": objects, "Quiet": True}, file)
        path = file.name

    try:
        result = aws(
            "delete-objects",
            "--bucket", bucket,
            "--delete", f"file://{path}",
        )
    finally:
        os.unlink(path)

    if result.get("Errors"):
        raise RuntimeError(f"S3 deletion errors: {result['Errors']}")

    total += len(objects)
    print(f"Removed {total} versions/delete markers")

print(f"Frontend bucket emptied successfully: {total} objects")
PY
