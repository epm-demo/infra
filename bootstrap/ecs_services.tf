data "aws_iam_policy_document" "ecs_service_plan" {
  for_each = local.ecs_services

  source_policy_documents = concat(
    [
      data.aws_iam_policy_document.ci_read[each.key].json,
      data.aws_iam_policy_document.state_read[each.key].json,
    ],
    each.key == "storefront" ? [data.aws_iam_policy_document.anthropic_secret_metadata.json] : [],
  )
}

data "aws_iam_policy_document" "anthropic_secret_metadata" {
  statement {
    sid       = "DescribeAnthropicSecret"
    actions   = ["secretsmanager:DescribeSecret", "secretsmanager:GetResourcePolicy"]
    resources = [data.aws_secretsmanager_secret.anthropic_api_key.arn]
  }
}

data "aws_iam_policy_document" "ecs_service_apply" {
  for_each = local.ecs_services

  source_policy_documents = concat(
    [
      data.aws_iam_policy_document.ci_read[each.key].json,
      data.aws_iam_policy_document.state_write[each.key].json,
      data.aws_iam_policy_document.runtime_role_admin[each.key].json,
      data.aws_iam_policy_document.queue_admin[each.key].json,
      data.aws_iam_policy_document.service_operations[each.key].json,
      data.aws_iam_policy_document.ecs_service_runtime_apply[each.key].json,
    ],
    each.key == "storefront" ? [data.aws_iam_policy_document.anthropic_secret_metadata.json] : [],
  )
}

data "aws_iam_policy_document" "ecs_service_runtime_apply" {
  for_each = local.ecs_services

  statement {
    sid       = "ManageOwnService"
    actions   = ["ecs:CreateService", "ecs:UpdateService", "ecs:DeleteService", "ecs:TagResource", "ecs:UntagResource"]
    resources = ["${local.arn.ecs}:service/epm-demo/epm-demo-${each.key}"]
  }

  statement {
    sid       = "RegisterTaskDefinitions"
    actions   = ["ecs:RegisterTaskDefinition", "ecs:DeregisterTaskDefinition"]
    resources = ["*"]
  }

  statement {
    sid       = "TagOwnTaskDefinitions"
    actions   = ["ecs:TagResource", "ecs:UntagResource"]
    resources = ["${local.arn.ecs}:task-definition/epm-demo-${each.key}:*"]
  }

  dynamic "statement" {
    for_each = each.value.load_balanced ? [each.key] : []

    content {
      sid = "ManageOwnTargetGroups"
      actions = [
        "elasticloadbalancing:CreateTargetGroup", "elasticloadbalancing:DeleteTargetGroup",
        "elasticloadbalancing:ModifyTargetGroup", "elasticloadbalancing:ModifyTargetGroupAttributes",
        "elasticloadbalancing:AddTags", "elasticloadbalancing:RemoveTags",
      ]
      resources = ["${local.arn.elasticloadbalancing}:targetgroup/epm-demo-${statement.value}-*/*"]
    }
  }

  dynamic "statement" {
    for_each = each.value.load_balanced ? [each.key] : []

    content {
      sid     = "CreateOwnTaggedListenerRules"
      actions = ["elasticloadbalancing:CreateRule", "elasticloadbalancing:AddTags"]
      resources = [
        "${local.arn.elasticloadbalancing}:listener/app/epm-demo/*",
        "${local.arn.elasticloadbalancing}:listener-rule/app/epm-demo/*",
      ]

      condition {
        test     = "StringEquals"
        variable = "aws:RequestTag/Service"
        values   = [statement.value]
      }
    }
  }

  dynamic "statement" {
    for_each = each.value.load_balanced ? [each.key] : []

    content {
      sid = "ManageOwnListenerRules"
      actions = [
        "elasticloadbalancing:ModifyRule", "elasticloadbalancing:DeleteRule", "elasticloadbalancing:SetRulePriorities",
        "elasticloadbalancing:AddTags", "elasticloadbalancing:RemoveTags",
      ]
      resources = ["${local.arn.elasticloadbalancing}:listener-rule/app/epm-demo/*"]

      condition {
        test     = "StringEquals"
        variable = "aws:ResourceTag/Service"
        values   = [statement.value]
      }
    }
  }

  dynamic "statement" {
    for_each = each.value.load_balanced ? [each.key] : []

    content {
      sid     = "ManageApiRoutesIntegrationsAuthorizers"
      actions = ["apigateway:GET", "apigateway:POST", "apigateway:PATCH", "apigateway:PUT", "apigateway:DELETE"]
      resources = [
        "${local.apigateway_arn}/apis/*/routes*",
        "${local.apigateway_arn}/apis/*/integrations*",
        "${local.apigateway_arn}/apis/*/authorizers*",
      ]
    }
  }

  dynamic "statement" {
    for_each = each.value.cognito_pool != "" ? [each.value.cognito_pool] : []

    content {
      sid = "ManageClientsInOwnUserPool"
      actions = [
        "cognito-idp:CreateUserPoolClient", "cognito-idp:UpdateUserPoolClient", "cognito-idp:DeleteUserPoolClient",
        "cognito-idp:CreateResourceServer", "cognito-idp:UpdateResourceServer", "cognito-idp:DeleteResourceServer",
      ]
      resources = ["${local.arn.cognito-idp}:userpool/*"]

      condition {
        test     = "StringEquals"
        variable = "aws:ResourceTag/Pool"
        values   = [statement.value]
      }
    }
  }

  dynamic "statement" {
    for_each = length(each.value.tables) > 0 ? [each.value.tables] : []

    content {
      sid = "ManageOwnTables"
      actions = [
        "dynamodb:CreateTable", "dynamodb:DeleteTable", "dynamodb:UpdateTable", "dynamodb:UpdateTimeToLive",
        "dynamodb:UpdateContinuousBackups", "dynamodb:TagResource", "dynamodb:UntagResource",
      ]
      resources = flatten([
        for table in statement.value : ["${local.arn.dynamodb}:table/${table}", "${local.arn.dynamodb}:table/${table}/index/*"]
      ])
    }
  }
}

data "aws_iam_policy_document" "ecs_service_deploy" {
  for_each = local.ecs_services

  statement {
    sid       = "EcrLogin"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }

  statement {
    sid = "PushOwnImages"
    actions = [
      "ecr:BatchCheckLayerAvailability", "ecr:InitiateLayerUpload", "ecr:UploadLayerPart",
      "ecr:CompleteLayerUpload", "ecr:PutImage", "ecr:BatchGetImage", "ecr:DescribeImages",
    ]
    resources = [data.aws_ecr_repository.service[each.key].arn]
  }

  statement {
    sid       = "RegisterTaskDefinitions"
    actions   = ["ecs:DescribeTaskDefinition", "ecs:RegisterTaskDefinition"]
    resources = ["*"]
  }

  statement {
    sid       = "TagOwnTaskDefinitions"
    actions   = ["ecs:TagResource"]
    resources = ["${local.arn.ecs}:task-definition/epm-demo-${each.key}:*"]
  }

  statement {
    sid       = "RollOutOwnService"
    actions   = ["ecs:DescribeServices", "ecs:UpdateService"]
    resources = ["${local.arn.ecs}:service/epm-demo/epm-demo-${each.key}"]
  }

  statement {
    sid       = "PassOwnTaskRoles"
    actions   = ["iam:PassRole"]
    resources = ["${local.iam_arn}:role/epm-demo-${each.key}-task", "${local.iam_arn}:role/epm-demo-${each.key}-exec"]

    condition {
      test     = "StringEquals"
      variable = "iam:PassedToService"
      values   = ["ecs-tasks.amazonaws.com"]
    }
  }

  statement {
    sid       = "RecordDeployedImageTag"
    actions   = ["ssm:GetParameter", "ssm:PutParameter"]
    resources = ["${local.arn.ssm}:parameter/epm-demo/${each.key}/image-tag"]
  }
}
