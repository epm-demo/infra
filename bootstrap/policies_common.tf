data "aws_iam_policy_document" "state_read" {
  for_each = local.state_keys

  statement {
    sid       = "ListStateBucket"
    actions   = ["s3:ListBucket"]
    resources = [local.state_bucket_arn]
  }

  statement {
    sid       = "ReadOwnState"
    actions   = ["s3:GetObject"]
    resources = ["${local.state_bucket_arn}/${each.value}"]
  }
}

data "aws_iam_policy_document" "state_write" {
  for_each = local.state_keys

  source_policy_documents = [data.aws_iam_policy_document.state_read[each.key].json]

  statement {
    sid       = "WriteOwnState"
    actions   = ["s3:PutObject"]
    resources = ["${local.state_bucket_arn}/${each.value}"]
  }

  statement {
    sid       = "LockOwnState"
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = ["${local.state_bucket_arn}/${each.value}.tflock"]
  }

  statement {
    sid     = "DenyObjectWritesOutsideOwnState"
    effect  = "Deny"
    actions = ["s3:PutObject", "s3:DeleteObject", "s3:DeleteObjectVersion"]
    not_resources = [
      "${local.state_bucket_arn}/${each.value}",
      "${local.state_bucket_arn}/${each.value}.tflock",
    ]
  }
}

data "aws_iam_policy_document" "ci_read" {
  for_each = local.ci_read_services

  statement {
    sid       = "DescribeStackServices"
    actions   = sort(distinct(flatten([for service in each.value : local.read_actions[service]])))
    resources = ["*"]
  }

  statement {
    sid     = "ReadContractParameters"
    actions = ["ssm:GetParameter", "ssm:GetParameters", "ssm:GetParametersByPath", "ssm:ListTagsForResource"]
    resources = flatten([
      for path in local.ci_parameter_paths[each.key] : [
        "${local.arn.ssm}:parameter/epm-demo/${path}",
        "${local.arn.ssm}:parameter/epm-demo/${path}/*",
      ]
    ])
  }

  dynamic "statement" {
    for_each = length(local.ci_runtime_role_patterns[each.key]) > 0 ? [local.ci_runtime_role_patterns[each.key]] : []

    content {
      sid       = "ReadOwnRuntimeRoles"
      actions   = ["iam:GetRole", "iam:GetRolePolicy", "iam:ListRolePolicies", "iam:ListAttachedRolePolicies", "iam:ListInstanceProfilesForRole"]
      resources = statement.value
    }
  }

  statement {
    sid       = "DenySecretValues"
    effect    = "Deny"
    actions   = ["secretsmanager:GetSecretValue", "secretsmanager:BatchGetSecretValue"]
    resources = ["*"]
  }
}

data "aws_iam_policy_document" "apply_guard" {
  statement {
    sid         = "DenyTrustRootAndPreexistingIam"
    effect      = "Deny"
    not_actions = ["iam:Get*", "iam:List*"]
    resources = concat(
      [
        "${local.iam_arn}:role/epm-demo-ci-*",
        "${local.iam_arn}:policy/epm-demo-ci-*",
        "${local.iam_arn}:role/credits-test-web-role-*",
        data.aws_iam_openid_connect_provider.github.arn,
      ],
      [for role in data.aws_iam_role.preexisting : role.arn],
    )
  }

  statement {
    sid       = "DenyBoundaryRemoval"
    effect    = "Deny"
    actions   = ["iam:DeleteRolePermissionsBoundary"]
    resources = ["*"]
  }

  statement {
    sid         = "DenyPreexistingBucketChanges"
    effect      = "Deny"
    not_actions = ["s3:Get*", "s3:List*"]
    resources   = [local.state_bucket_arn, data.aws_s3_bucket.lambda_artifacts.arn]
  }

  statement {
    sid         = "DenyEcrRepositoryChanges"
    effect      = "Deny"
    not_actions = ["ecr:Describe*", "ecr:List*", "ecr:Get*", "ecr:BatchGet*", "ecr:BatchCheck*"]
    resources   = [for repository in data.aws_ecr_repository.service : repository.arn]
  }

  statement {
    sid         = "DenyAnthropicSecretChanges"
    effect      = "Deny"
    not_actions = ["secretsmanager:DescribeSecret", "secretsmanager:GetResourcePolicy"]
    resources   = [data.aws_secretsmanager_secret.anthropic_api_key.arn]
  }

  statement {
    sid         = "DenyTelegramBotTokenChanges"
    effect      = "Deny"
    not_actions = ["secretsmanager:DescribeSecret", "secretsmanager:GetResourcePolicy"]
    resources   = [local.telegram_bot_token_arn]
  }

  statement {
    sid         = "DenySesIdentityChanges"
    effect      = "Deny"
    not_actions = ["ses:Get*", "ses:List*"]
    resources   = ["${local.arn.ses}:identity/*"]
  }

  statement {
    sid         = "DenyBudgetChanges"
    effect      = "Deny"
    not_actions = ["budgets:View*", "budgets:Describe*"]
    resources   = ["arn:aws:budgets::${local.account_id}:budget/*"]
  }

  statement {
    sid         = "DenyDefaultVpcChanges"
    effect      = "Deny"
    not_actions = ["ec2:Describe*", "ec2:Get*"]
    resources   = ["*"]

    condition {
      test     = "ArnEquals"
      variable = "ec2:Vpc"
      values   = [data.aws_vpc.default.arn]
    }
  }

  statement {
    sid         = "DenyDefaultNetworkResourceChanges"
    effect      = "Deny"
    not_actions = ["ec2:Describe*", "ec2:Get*"]
    resources   = [data.aws_vpc.default.arn, data.aws_security_group.launch_wizard.arn, data.aws_internet_gateway.default.arn]
  }

  statement {
    sid       = "DenyPaidNetworkEgress"
    effect    = "Deny"
    actions   = ["ec2:CreateNatGateway", "ec2:AllocateAddress"]
    resources = ["*"]
  }
}

data "aws_iam_policy_document" "runtime_role_admin" {
  for_each = local.runtime_role_owners

  statement {
    sid       = "WriteRuntimeRolesWithBoundary"
    actions   = ["iam:CreateRole", "iam:PutRolePermissionsBoundary", "iam:PutRolePolicy", "iam:DeleteRolePolicy"]
    resources = local.ci_runtime_role_patterns[each.key]

    condition {
      test     = "StringEquals"
      variable = "iam:PermissionsBoundary"
      values   = [local.boundary_arn[each.value.boundary]]
    }
  }

  statement {
    sid       = "ManageRuntimeRoles"
    actions   = ["iam:DeleteRole", "iam:TagRole", "iam:UntagRole", "iam:UpdateRole", "iam:UpdateRoleDescription", "iam:UpdateAssumeRolePolicy"]
    resources = local.ci_runtime_role_patterns[each.key]
  }

  statement {
    sid       = "PassRuntimeRoles"
    actions   = ["iam:PassRole"]
    resources = local.ci_runtime_role_patterns[each.key]

    condition {
      test     = "StringEquals"
      variable = "iam:PassedToService"
      values   = [each.value.principal]
    }
  }
}

data "aws_iam_policy_document" "queue_admin" {
  for_each = local.runtime_services

  statement {
    sid       = "ManageOwnQueues"
    actions   = ["sqs:CreateQueue", "sqs:DeleteQueue", "sqs:SetQueueAttributes", "sqs:TagQueue", "sqs:UntagQueue"]
    resources = ["${local.arn.sqs}:${each.key}", "${local.arn.sqs}:${each.key}-dlq"]
  }

  statement {
    sid       = "SubscribeOwnQueueToEvents"
    actions   = ["sns:Subscribe"]
    resources = [local.events_topic_arn]

    condition {
      test     = "StringEquals"
      variable = "sns:Endpoint"
      values   = ["${local.arn.sqs}:${each.key}"]
    }

    condition {
      test     = "StringEquals"
      variable = "sns:Protocol"
      values   = ["sqs"]
    }
  }

  statement {
    sid       = "ManageEventSubscriptions"
    actions   = ["sns:Unsubscribe", "sns:SetSubscriptionAttributes"]
    resources = [local.events_topic_arn, "${local.events_topic_arn}:*"]
  }
}

data "aws_iam_policy_document" "service_operations" {
  for_each = local.runtime_services

  statement {
    sid = "ManageOwnLogGroup"
    actions = [
      "logs:CreateLogGroup", "logs:DeleteLogGroup", "logs:PutRetentionPolicy", "logs:DeleteRetentionPolicy",
      "logs:TagResource", "logs:UntagResource", "logs:TagLogGroup", "logs:UntagLogGroup",
    ]
    resources = ["${local.arn.logs}:log-group:${each.value.log_group}", "${local.arn.logs}:log-group:${each.value.log_group}:*"]
  }

  statement {
    sid       = "ManageOwnAlarms"
    actions   = ["cloudwatch:PutMetricAlarm", "cloudwatch:DeleteAlarms", "cloudwatch:TagResource", "cloudwatch:UntagResource"]
    resources = ["${local.arn.cloudwatch}:alarm:epm-demo-${each.key}-*"]
  }

  statement {
    sid       = "WriteOwnParameters"
    actions   = ["ssm:PutParameter", "ssm:DeleteParameter", "ssm:AddTagsToResource", "ssm:RemoveTagsFromResource"]
    resources = ["${local.arn.ssm}:parameter/epm-demo/${each.key}/*"]
  }
}
