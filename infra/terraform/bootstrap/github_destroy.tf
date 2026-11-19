# Deliberately powerful, temporary teardown role: only trusted repository
# environments can assume it. Destroy bootstrap locally after use.
data "aws_iam_policy_document" "github_destroy_assume" {
  statement {
    sid     = "GitHubActionsDevDestroy"
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values = [
        "repo:CloudRizz@154384774/url-shortener-ecs-v2@1424591838:environment:dev-destroy-plan",
        "repo:CloudRizz@154384774/url-shortener-ecs-v2@1424591838:environment:dev-destroy"
      ]
    }
  }
}

resource "aws_iam_role" "github_destroy" {
  name               = "url-shortener-ecs-v2-dev-github-destroy"
  assume_role_policy = data.aws_iam_policy_document.github_destroy_assume.json
  tags = {
    Name        = "url-shortener-ecs-v2-dev-github-destroy"
    Environment = "dev"
    ManagedBy   = "Terraform"
  }
}

# Broad permissions required across 48 resource types, including read,
# update and deletion. This is NOT a generic deployment or production role.
# Delete it immediately following application teardown.
data "aws_caller_identity" "github_destroy" {}
data "aws_partition" "github_destroy" {}

resource "aws_iam_role_policy" "github_destroy" {
  name = "shrnk-dev-terraform-destroy"
  role = aws_iam_role.github_destroy.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "ManageShrnkDevInfrastructure"
        Effect = "Allow"
        Action = [
          "acm:*", "cloudfront:*", "cloudwatch:*", "logs:*",
          "ec2:*", "ecr:*", "ecs:*", "elasticache:*",
          "elasticloadbalancing:*", "rds:*", "route53:*",
          "s3:*", "secretsmanager:*", "sqs:*", "wafv2:*",
          "sts:GetCallerIdentity"
        ]
        Resource = "*"
      },
      {
        Sid      = "ReadIAM"
        Effect   = "Allow"
        Action   = ["iam:Get*", "iam:List*"]
        Resource = "*"
      },
      {
        Sid    = "ManageAppIAMOnly"
        Effect = "Allow"
        Action = [
          "iam:DeleteRole", "iam:DeleteRolePolicy", "iam:DetachRolePolicy",
          "iam:PassRole", "iam:UpdateAssumeRolePolicy",
          "iam:RemoveRoleFromInstanceProfile"
        ]
        Resource = "arn:${data.aws_partition.github_destroy.partition}:iam::${data.aws_caller_identity.github_destroy.account_id}:role/url-shortener-ecs-v2-dev-*"
      },
      {
        Sid      = "NeverDeleteBootstrapBucket"
        Effect   = "Deny"
        Action   = ["s3:DeleteBucket", "s3:PutBucketPolicy", "s3:DeleteBucketPolicy"]
        Resource = aws_s3_bucket.terraform_state.arn
      },
      {
        Sid      = "NeverDeleteRemoteState"
        Effect   = "Deny"
        Action   = ["s3:DeleteObject", "s3:DeleteObjectVersion"]
        Resource = "${aws_s3_bucket.terraform_state.arn}/url-shortener-ecs-v2/dev/terraform.tfstate"
      },
      {
        Sid    = "NeverDeleteBootstrapRoles"
        Effect = "Deny"
        Action = ["iam:DeleteRole", "iam:DeleteRolePolicy", "iam:DetachRolePolicy"]
        Resource = [
          aws_iam_role.github_destroy.arn,
          "arn:${data.aws_partition.github_destroy.partition}:iam::${data.aws_caller_identity.github_destroy.account_id}:role/url-shortener-ecs-v2-dev-github-deploy"
        ]
      }
    ]
  })
}
