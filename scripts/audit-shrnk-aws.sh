#!/usr/bin/env bash
set -uo pipefail
ACCOUNT=241533134898
REGION=eu-west-2
PREFIX='url-shortener-ecs-v2\|urlsv2-dev\|shrnk'
if [[ "$(aws sts get-caller-identity --query Account --output text)" != "$ACCOUNT" ]]; then
  echo 'ERROR: wrong AWS account'; exit 1
fi
matches=0
scan() {
  local label="$1"; shift
  local output
  if ! output=$("$@" 2>&1); then
    echo "[CHECK MANUALLY] $label: $output"
    matches=$((matches+1))
    return
  fi
  local found
  found=$(printf '%s\n' "$output" | grep -Ei "$PREFIX" || true)
  if [[ -n "$found" ]]; then
    echo "[REMAINING] $label"
    printf '%s\n' "$found" | head -n 20
    matches=$((matches+1))
  else
    echo "[none] $label"
  fi
}
scan 'S3 buckets' aws s3api list-buckets --query 'Buckets[].Name' --output text
scan 'ECS clusters' aws ecs list-clusters --region "$REGION" --query 'clusterArns' --output text
scan 'ECR repositories' aws ecr describe-repositories --region "$REGION" --query 'repositories[].repositoryName' --output text
scan 'RDS databases' aws rds describe-db-instances --region "$REGION" --query 'DBInstances[].DBInstanceIdentifier' --output text
scan 'RDS snapshots' aws rds describe-db-snapshots --region "$REGION" --snapshot-type manual --query 'DBSnapshots[].DBSnapshotIdentifier' --output text
scan 'Redis clusters' aws elasticache describe-replication-groups --region "$REGION" --query 'ReplicationGroups[].ReplicationGroupId' --output text
scan 'Load balancers' aws elbv2 describe-load-balancers --region "$REGION" --query 'LoadBalancers[].LoadBalancerName' --output text
scan 'SQS queues' aws sqs list-queues --region "$REGION" --query 'QueueUrls' --output text
scan 'Secrets (including pending deletion)' aws secretsmanager list-secrets --region "$REGION" --include-planned-deletion --query 'SecretList[].Name' --output text
scan 'CloudWatch log groups' aws logs describe-log-groups --region "$REGION" --query 'logGroups[].logGroupName' --output text
scan 'IAM roles' aws iam list-roles --query 'Roles[].RoleName' --output text
scan 'VPCs' aws ec2 describe-vpcs --region "$REGION" --query 'Vpcs[].Tags' --output json
scan 'CloudFront distributions' aws cloudfront list-distributions --query 'DistributionList.Items[].[Id,Aliases.Items]' --output json
scan 'WAF regional' aws wafv2 list-web-acls --scope REGIONAL --region "$REGION" --query 'WebACLs[].Name' --output text
scan 'ACM London' aws acm list-certificates --region "$REGION" --query 'CertificateSummaryList[].DomainName' --output text
scan 'ACM Virginia' aws acm list-certificates --region us-east-1 --query 'CertificateSummaryList[].DomainName' --output text
while read -r zone; do
  [[ -z "$zone" ]] && continue
  scan "Route53 records $zone" aws route53 list-resource-record-sets --hosted-zone-id "$zone" --query 'ResourceRecordSets[].Name' --output text
done < <(aws route53 list-hosted-zones --query 'HostedZones[].Id' --output text | tr '\t' '\n')
scan 'Tagged resources London' aws resourcegroupstaggingapi get-resources --region "$REGION" --tag-filters Key=Project,Values=url-shortener-ecs-v2 --query 'ResourceTagMappingList[].ResourceARN' --output text
scan 'Tagged resources Virginia' aws resourcegroupstaggingapi get-resources --region us-east-1 --tag-filters Key=Project,Values=url-shortener-ecs-v2 --query 'ResourceTagMappingList[].ResourceARN' --output text
printf '\nAudit checks with matches/errors: %s\n' "$matches"
echo 'Audit is a discovery aid, not proof of zero AWS charges. Also check Cost Explorer and AWS Billing.'
[[ "$matches" -eq 0 ]]
