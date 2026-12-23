locals {
  boundary_documents = {
    supply       = data.aws_iam_policy_document.supply_boundary.json
    storefront   = data.aws_iam_policy_document.storefront_boundary.json
    notification = data.aws_iam_policy_document.notification_boundary.json
    report       = data.aws_iam_policy_document.report_boundary.json
    foundation   = data.aws_iam_policy_document.foundation_boundary.json
  }

  queue_consumer_actions = ["sqs:GetQueueUrl", "sqs:GetQueueAttributes", "sqs:ReceiveMessage", "sqs:DeleteMessage", "sqs:ChangeMessageVisibility"]
}

resource "aws_iam_policy" "boundary" {
  for_each = local.boundary_documents

  name        = "epm-demo-ci-boundary-${each.key}"
  description = "Permissions boundary for runtime roles created by the ${each.key} Terraform apply role."
  policy      = each.value
}

data "aws_iam_policy_document" "ecs_task_boundary_base" {
  for_each = local.ecs_services

  statement {
    sid       = "EcrLogin"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }

  statement {
    sid       = "PullOwnImage"
    actions   = ["ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer", "ecr:BatchCheckLayerAvailability"]
    resources = [data.aws_ecr_repository.service[each.key].arn]
  }

  statement {
    sid       = "WriteOwnLogs"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${local.arn.logs}:log-group:${local.runtime_services[each.key].log_group}:*"]
  }

  statement {
    sid       = "ConsumeOwnQueue"
    actions   = local.queue_consumer_actions
    resources = ["${local.arn.sqs}:${each.key}"]
  }

  statement {
    sid       = "SendTraces"
    actions   = ["xray:PutTraceSegments"]
    resources = ["*"]
  }
}

data "aws_iam_policy_document" "publish_events" {
  statement {
    sid       = "PublishEvents"
    actions   = ["sns:Publish"]
    resources = [local.events_topic_arn]
  }
}

data "aws_iam_policy_document" "read_rds_managed_secret" {
  statement {
    sid       = "ReadRdsManagedSecret"
    actions   = ["secretsmanager:GetSecretValue"]
    resources = [local.rds_managed_secret_arn]
  }
}

data "aws_iam_policy_document" "supply_boundary" {
  source_policy_documents = [
    data.aws_iam_policy_document.ecs_task_boundary_base["supply"].json,
    data.aws_iam_policy_document.publish_events.json,
    data.aws_iam_policy_document.read_rds_managed_secret.json,
  ]
}

data "aws_iam_policy_document" "storefront_boundary" {
  source_policy_documents = [
    data.aws_iam_policy_document.ecs_task_boundary_base["storefront"].json,
    data.aws_iam_policy_document.publish_events.json,
  ]

  statement {
    sid = "UseOwnTables"
    actions = [
      "dynamodb:GetItem", "dynamodb:PutItem", "dynamodb:UpdateItem", "dynamodb:DeleteItem",
      "dynamodb:Query", "dynamodb:Scan", "dynamodb:ConditionCheckItem",
    ]
    resources = flatten([
      for table in local.ecs_services.storefront.tables :
      ["${local.arn.dynamodb}:table/${table}", "${local.arn.dynamodb}:table/${table}/index/*"]
    ])
  }

  statement {
    sid       = "ProvisionCustomers"
    actions   = ["cognito-idp:AdminCreateUser", "cognito-idp:AdminGetUser"]
    resources = ["${local.arn.cognito-idp}:userpool/*"]
  }

  statement {
    sid       = "ReadAnthropicApiKey"
    actions   = ["secretsmanager:GetSecretValue"]
    resources = [data.aws_secretsmanager_secret.anthropic_api_key.arn]
  }
}

data "aws_iam_policy_document" "notification_boundary" {
  source_policy_documents = [data.aws_iam_policy_document.ecs_task_boundary_base["notification"].json]

  statement {
    sid = "UseOwnTables"
    actions = [
      "dynamodb:GetItem", "dynamodb:PutItem", "dynamodb:UpdateItem", "dynamodb:DeleteItem",
      "dynamodb:Query", "dynamodb:ConditionCheckItem",
    ]
    resources = flatten([
      for table in local.ecs_services.notification.tables :
      ["${local.arn.dynamodb}:table/${table}", "${local.arn.dynamodb}:table/${table}/index/*"]
    ])
  }

  statement {
    sid       = "SendFromVerifiedSender"
    actions   = ["ses:SendEmail"]
    resources = [data.aws_sesv2_email_identity.sender.arn]
  }

  statement {
    sid       = "ReadTelegramBotToken"
    actions   = ["secretsmanager:GetSecretValue"]
    resources = [local.telegram_bot_token_arn]
  }
}

data "aws_iam_policy_document" "report_boundary" {
  source_policy_documents = [data.aws_iam_policy_document.publish_events.json]

  statement {
    sid       = "WriteOwnLogs"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${local.arn.logs}:log-group:${local.runtime_services.report.log_group}:*"]
  }

  statement {
    sid = "ManageVpcNetworkInterfaces"
    actions = [
      "ec2:CreateNetworkInterface", "ec2:DescribeNetworkInterfaces", "ec2:DescribeSubnets", "ec2:DeleteNetworkInterface",
      "ec2:AssignPrivateIpAddresses", "ec2:UnassignPrivateIpAddresses",
    ]
    resources = ["*"]
  }

  statement {
    sid       = "ConsumeReportQueue"
    actions   = local.queue_consumer_actions
    resources = ["${local.arn.sqs}:report"]
  }

  statement {
    sid       = "StoreReportPdfs"
    actions   = ["s3:PutObject", "s3:GetObject"]
    resources = ["${local.report_pdf_bucket_arn}/reports/*"]
  }

  statement {
    sid       = "ConnectAsReportDbUser"
    actions   = ["rds-db:connect"]
    resources = ["${local.arn.rds-db}:dbuser:*/report"]
  }

  statement {
    sid       = "SendTraces"
    actions   = ["xray:PutTraceSegments", "xray:PutTelemetryRecords"]
    resources = ["*"]
  }
}

data "aws_iam_policy_document" "foundation_boundary" {
  source_policy_documents = [data.aws_iam_policy_document.read_rds_managed_secret.json]

  statement {
    sid       = "WriteDbAdminLogs"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${local.arn.logs}:log-group:/ecs/epm-demo-dbadmin:*"]
  }
}
