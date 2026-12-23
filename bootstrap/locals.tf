locals {
  account_id = data.aws_caller_identity.current.account_id
  region     = data.aws_region.current.region

  arn = {
    for service in [
      "application-autoscaling", "cloudwatch", "cognito-idp", "dynamodb", "ecs", "elasticache", "elasticloadbalancing",
      "lambda", "logs", "rds", "rds-db", "secretsmanager", "ses", "sns", "sqs", "ssm",
    ] : service => "arn:aws:${service}:${local.region}:${local.account_id}"
  }
  iam_arn        = "arn:aws:iam::${local.account_id}"
  cloudfront_arn = "arn:aws:cloudfront::${local.account_id}"
  apigateway_arn = "arn:aws:apigateway:${local.region}::"

  ci_repositories = {
    infra        = "infra"
    supply       = "supply"
    storefront   = "storefront"
    notification = "notification"
    report       = "report"
    web          = "storefront-web"
  }

  ci_subjects = {
    plan   = "pull_request"
    apply  = "ref:refs/heads/develop"
    deploy = "environment:development"
  }

  ci_roles = {
    for pair in setproduct(keys(local.ci_repositories), keys(local.ci_subjects)) :
    "${pair[0]}-${pair[1]}" => {
      repository = local.ci_repositories[pair[0]]
      subject    = local.ci_subjects[pair[1]]
    }
    if !(pair[0] == "infra" && pair[1] == "deploy")
  }

  state_bucket_arn = data.aws_s3_bucket.terraform_state.arn
  state_keys = {
    infra        = "epm-demo/terraform.tfstate"
    supply       = "epm-demo/supply/terraform.tfstate"
    storefront   = "epm-demo/storefront/terraform.tfstate"
    notification = "epm-demo/notification/terraform.tfstate"
    report       = "epm-demo/report/terraform.tfstate"
    web          = "epm-demo/storefront-web/terraform.tfstate"
  }

  ecs_services = {
    supply = {
      tables        = []
      load_balanced = true
      autoscaled    = true
      cognito_pool  = "erp"
    }
    storefront = {
      tables        = ["storefront-folders", "storefront-products", "storefront-clients", "storefront-orders", "storefront-outbox"]
      load_balanced = true
      autoscaled    = true
      cognito_pool  = ""
    }
    notification = {
      tables        = ["notification-recipients", "notification-telegram-codes", "notification-inbox", "notification"]
      load_balanced = true
      autoscaled    = false
      cognito_pool  = ""
    }
  }

  runtime_services = {
    supply       = { log_group = "/ecs/epm-demo-supply" }
    storefront   = { log_group = "/ecs/epm-demo-storefront" }
    notification = { log_group = "/ecs/epm-demo-notification" }
    report       = { log_group = "/aws/lambda/epm-demo-report" }
  }

  runtime_role_owners = {
    infra        = { boundary = "foundation", principal = "ecs-tasks.amazonaws.com" }
    supply       = { boundary = "supply", principal = "ecs-tasks.amazonaws.com" }
    storefront   = { boundary = "storefront", principal = "ecs-tasks.amazonaws.com" }
    notification = { boundary = "notification", principal = "ecs-tasks.amazonaws.com" }
    report       = { boundary = "report", principal = "lambda.amazonaws.com" }
  }

  boundary_arn = {
    for name in ["supply", "storefront", "notification", "report", "foundation"] :
    name => "${local.iam_arn}:policy/epm-demo-ci-boundary-${name}"
  }

  db_instance_identifier = "epm-demo-postgres"
  rds_managed_secret_arn = "${local.arn.secretsmanager}:secret:rds!db-*"
  telegram_bot_token_arn = "${local.arn.secretsmanager}:secret:epm-demo/telegram-bot-token-??????"
  events_topic_arn       = "${local.arn.sns}:events"
  report_function_arn    = "${local.arn.lambda}:function:epm-demo-report"
  report_pdf_bucket_arn  = "arn:aws:s3:::epm-demo-report-pdfs-${local.account_id}"
  web_site_bucket_arn    = "arn:aws:s3:::epm-demo-web-site-${local.account_id}"

  read_actions = {
    apigateway  = ["apigateway:GET"]
    autoscaling = ["application-autoscaling:DescribeScalableTargets", "application-autoscaling:DescribeScalingPolicies", "application-autoscaling:DescribeScalingActivities", "application-autoscaling:ListTagsForResource"]
    cloudfront  = ["cloudfront:Get*", "cloudfront:List*", "cloudfront:DescribeFunction"]
    cloudwatch  = ["cloudwatch:DescribeAlarms", "cloudwatch:ListTagsForResource"]
    cognito     = ["cognito-idp:DescribeUserPool", "cognito-idp:DescribeUserPoolClient", "cognito-idp:DescribeUserPoolDomain", "cognito-idp:DescribeResourceServer", "cognito-idp:GetUserPoolMfaConfig", "cognito-idp:ListTagsForResource", "cognito-idp:ListUserPoolClients"]
    dynamodb    = ["dynamodb:Describe*", "dynamodb:ListTagsOfResource"]
    ec2         = ["ec2:Describe*"]
    ecr         = ["ecr:DescribeRepositories", "ecr:DescribeImages", "ecr:ListTagsForResource"]
    ecs         = ["ecs:Describe*", "ecs:List*"]
    elasticache = ["elasticache:Describe*", "elasticache:ListTagsForResource"]
    elbv2       = ["elasticloadbalancing:Describe*"]
    lambda      = ["lambda:Get*", "lambda:List*"]
    logs        = ["logs:DescribeLogGroups", "logs:ListTagsForResource", "logs:ListTagsLogGroup", "logs:DescribeResourcePolicies", "logs:GetLogDelivery", "logs:ListLogDeliveries"]
    rds         = ["rds:Describe*", "rds:ListTagsForResource"]
    ses         = ["ses:GetEmailIdentity", "ses:ListTagsForResource"]
    sns         = ["sns:GetTopicAttributes", "sns:GetSubscriptionAttributes", "sns:GetDataProtectionPolicy", "sns:ListTagsForResource", "sns:ListSubscriptionsByTopic"]
    sqs         = ["sqs:GetQueueAttributes", "sqs:GetQueueUrl", "sqs:ListQueueTags", "sqs:ListDeadLetterSourceQueues"]
    ssm         = ["ssm:DescribeParameters"]
  }

  ci_read_services = {
    infra        = ["apigateway", "cloudwatch", "cognito", "ec2", "ecs", "elasticache", "elbv2", "logs", "rds", "sns", "ssm"]
    supply       = ["apigateway", "autoscaling", "cloudwatch", "cognito", "ec2", "ecr", "ecs", "elbv2", "logs", "sns", "sqs", "ssm"]
    storefront   = ["apigateway", "autoscaling", "cloudwatch", "dynamodb", "ec2", "ecr", "ecs", "elbv2", "logs", "sns", "sqs", "ssm"]
    notification = ["apigateway", "cloudwatch", "dynamodb", "ec2", "ecr", "ecs", "elbv2", "logs", "ses", "sns", "sqs", "ssm"]
    report       = ["cloudwatch", "ec2", "lambda", "logs", "sns", "sqs", "ssm"]
    web          = ["cloudfront", "cognito", "ssm"]
  }

  ci_parameter_paths = {
    infra        = ["foundation"]
    supply       = ["foundation", "supply"]
    storefront   = ["foundation", "storefront-web", "storefront"]
    notification = ["foundation", "storefront-web", "notification"]
    report       = ["foundation", "report"]
    web          = ["foundation", "storefront-web"]
  }

  ci_runtime_role_patterns = {
    infra        = ["${local.iam_arn}:role/epm-demo-dbadmin-*"]
    supply       = ["${local.iam_arn}:role/epm-demo-supply-*"]
    storefront   = ["${local.iam_arn}:role/epm-demo-storefront-*"]
    notification = ["${local.iam_arn}:role/epm-demo-notification-*"]
    report       = ["${local.iam_arn}:role/epm-demo-report-*"]
    web          = []
  }

  s3_bucket_admin_actions = [
    "s3:CreateBucket", "s3:DeleteBucket*", "s3:PutBucket*", "s3:PutLifecycleConfiguration",
    "s3:PutEncryptionConfiguration", "s3:GetBucket*", "s3:GetLifecycleConfiguration",
    "s3:GetEncryptionConfiguration", "s3:GetAccelerateConfiguration", "s3:GetReplicationConfiguration",
    "s3:GetIntelligentTieringConfiguration", "s3:ListBucket",
    "s3:TagResource", "s3:UntagResource", "s3:ListTagsForResource",
  ]
}
