data "aws_iam_policy_document" "infra_plan" {
  source_policy_documents = [
    data.aws_iam_policy_document.ci_read["infra"].json,
    data.aws_iam_policy_document.state_read["infra"].json,
    data.aws_iam_policy_document.infra_managed_secret_read.json,
  ]
}

data "aws_iam_policy_document" "infra_managed_secret_read" {
  statement {
    sid       = "DescribeRdsManagedSecret"
    actions   = ["secretsmanager:DescribeSecret", "secretsmanager:GetResourcePolicy"]
    resources = [local.rds_managed_secret_arn]
  }
}

data "aws_iam_policy_document" "infra_apply" {
  source_policy_documents = [
    data.aws_iam_policy_document.ci_read["infra"].json,
    data.aws_iam_policy_document.infra_managed_secret_read.json,
    data.aws_iam_policy_document.state_write["infra"].json,
    data.aws_iam_policy_document.infra_platform_apply.json,
    data.aws_iam_policy_document.infra_service_linked_roles.json,
    data.aws_iam_policy_document.runtime_role_admin["infra"].json,
  ]
}

data "aws_iam_policy_document" "infra_network_and_data_apply" {
  source_policy_documents = [
    data.aws_iam_policy_document.infra_network_apply.json,
    data.aws_iam_policy_document.infra_data_apply.json,
  ]
}

resource "aws_iam_policy" "infra_network_and_data_apply" {
  name        = "epm-demo-ci-infra-apply-network-data"
  description = "Foundation network, database and cache writes for epm-demo-ci-infra-apply (kept apart to stay under the inline policy size limit)."
  policy      = data.aws_iam_policy_document.infra_network_and_data_apply.json
}

resource "aws_iam_role_policy_attachment" "infra_network_and_data_apply" {
  role       = aws_iam_role.ci["infra-apply"].name
  policy_arn = aws_iam_policy.infra_network_and_data_apply.arn
}

data "aws_iam_policy_document" "infra_network_apply" {
  statement {
    sid = "ManageFoundationNetwork"
    actions = [
      "ec2:CreateVpc", "ec2:DeleteVpc", "ec2:ModifyVpcAttribute",
      "ec2:CreateSubnet", "ec2:DeleteSubnet", "ec2:ModifySubnetAttribute",
      "ec2:CreateInternetGateway", "ec2:DeleteInternetGateway", "ec2:AttachInternetGateway", "ec2:DetachInternetGateway",
      "ec2:CreateRouteTable", "ec2:DeleteRouteTable", "ec2:AssociateRouteTable", "ec2:DisassociateRouteTable",
      "ec2:CreateRoute", "ec2:DeleteRoute", "ec2:ReplaceRoute",
      "ec2:CreateSecurityGroup", "ec2:DeleteSecurityGroup",
      "ec2:AuthorizeSecurityGroupIngress", "ec2:AuthorizeSecurityGroupEgress",
      "ec2:RevokeSecurityGroupIngress", "ec2:RevokeSecurityGroupEgress",
      "ec2:ModifySecurityGroupRules", "ec2:UpdateSecurityGroupRuleDescriptionsIngress", "ec2:UpdateSecurityGroupRuleDescriptionsEgress",
      "ec2:CreateVpcEndpoint", "ec2:DeleteVpcEndpoints", "ec2:ModifyVpcEndpoint",
      "ec2:CreateTags", "ec2:DeleteTags", "ec2:ValidateSecurityGroupQuotasForInterface",
    ]
    resources = ["*"]
  }
}

data "aws_iam_policy_document" "infra_platform_apply" {
  statement {
    sid       = "ManageCluster"
    actions   = ["ecs:CreateCluster", "ecs:DeleteCluster", "ecs:UpdateCluster", "ecs:UpdateClusterSettings", "ecs:PutClusterCapacityProviders", "ecs:TagResource", "ecs:UntagResource"]
    resources = ["${local.arn.ecs}:cluster/epm-demo"]
  }

  statement {
    sid       = "RegisterDbAdminTaskDefinition"
    actions   = ["ecs:RegisterTaskDefinition", "ecs:DeregisterTaskDefinition"]
    resources = ["*"]
  }

  statement {
    sid       = "TagDbAdminTaskDefinition"
    actions   = ["ecs:TagResource", "ecs:UntagResource"]
    resources = ["${local.arn.ecs}:task-definition/epm-demo-dbadmin:*"]
  }

  statement {
    sid = "ManageLoadBalancer"
    actions = [
      "elasticloadbalancing:CreateLoadBalancer", "elasticloadbalancing:DeleteLoadBalancer",
      "elasticloadbalancing:ModifyLoadBalancerAttributes", "elasticloadbalancing:SetSecurityGroups", "elasticloadbalancing:SetSubnets",
      "elasticloadbalancing:CreateListener", "elasticloadbalancing:DeleteListener", "elasticloadbalancing:ModifyListener",
      "elasticloadbalancing:ModifyListenerAttributes", "elasticloadbalancing:AddTags", "elasticloadbalancing:RemoveTags",
    ]
    resources = [
      "${local.arn.elasticloadbalancing}:loadbalancer/app/epm-demo/*",
      "${local.arn.elasticloadbalancing}:listener/app/epm-demo/*",
    ]
  }

  statement {
    sid = "ManageHttpApiAndVpcLink"
    actions = [
      "apigateway:GET", "apigateway:POST", "apigateway:PATCH", "apigateway:PUT", "apigateway:DELETE",
      "apigateway:TagResource", "apigateway:UntagResource",
    ]
    resources = [
      "${local.apigateway_arn}/apis",
      "${local.apigateway_arn}/apis/*",
      "${local.apigateway_arn}/vpclinks",
      "${local.apigateway_arn}/vpclinks/*",
      "${local.apigateway_arn}/tags/*",
    ]
  }

  statement {
    sid = "ConfigureApiAccessLogDelivery"
    actions = [
      "logs:CreateLogDelivery", "logs:GetLogDelivery", "logs:UpdateLogDelivery", "logs:DeleteLogDelivery",
      "logs:ListLogDeliveries", "logs:PutResourcePolicy", "logs:DescribeResourcePolicies",
    ]
    resources = ["*"]
  }

  statement {
    sid = "ManageFoundationLogGroups"
    actions = [
      "logs:CreateLogGroup", "logs:DeleteLogGroup", "logs:PutRetentionPolicy", "logs:DeleteRetentionPolicy",
      "logs:TagResource", "logs:UntagResource", "logs:TagLogGroup", "logs:UntagLogGroup",
    ]
    resources = [
      "${local.arn.logs}:log-group:/aws/apigateway/epm-demo",
      "${local.arn.logs}:log-group:/aws/apigateway/epm-demo:*",
      "${local.arn.logs}:log-group:/ecs/epm-demo-dbadmin",
      "${local.arn.logs}:log-group:/ecs/epm-demo-dbadmin:*",
    ]
  }

  statement {
    sid       = "CreateUserPools"
    actions   = ["cognito-idp:CreateUserPool"]
    resources = ["*"]
  }

  statement {
    sid = "ManageUserPools"
    actions = [
      "cognito-idp:UpdateUserPool", "cognito-idp:DeleteUserPool", "cognito-idp:SetUserPoolMfaConfig",
      "cognito-idp:CreateUserPoolDomain", "cognito-idp:UpdateUserPoolDomain", "cognito-idp:DeleteUserPoolDomain",
      "cognito-idp:TagResource", "cognito-idp:UntagResource",
    ]
    resources = ["${local.arn.cognito-idp}:userpool/*"]
  }

  statement {
    sid       = "ManageTopics"
    actions   = ["sns:CreateTopic", "sns:DeleteTopic", "sns:SetTopicAttributes", "sns:TagResource", "sns:UntagResource"]
    resources = [local.events_topic_arn, "${local.arn.sns}:epm-demo-alarms"]
  }

  statement {
    sid       = "WriteFoundationParameters"
    actions   = ["ssm:PutParameter", "ssm:DeleteParameter", "ssm:AddTagsToResource", "ssm:RemoveTagsFromResource"]
    resources = ["${local.arn.ssm}:parameter/epm-demo/foundation/*"]
  }

  statement {
    sid       = "ManageFoundationAlarms"
    actions   = ["cloudwatch:PutMetricAlarm", "cloudwatch:DeleteAlarms", "cloudwatch:TagResource", "cloudwatch:UntagResource"]
    resources = ["${local.arn.cloudwatch}:alarm:epm-demo-foundation-*"]
  }
}

data "aws_iam_policy_document" "infra_data_apply" {
  statement {
    sid       = "DescribeManagedSecretKey"
    actions   = ["kms:DescribeKey"]
    resources = [data.aws_kms_alias.secretsmanager.target_key_arn]
  }

  statement {
    sid = "ManageDatabase"
    actions = [
      "rds:CreateDBInstance", "rds:DeleteDBInstance", "rds:ModifyDBInstance", "rds:RebootDBInstance",
      "rds:CreateDBSubnetGroup", "rds:DeleteDBSubnetGroup", "rds:ModifyDBSubnetGroup",
      "rds:AddTagsToResource", "rds:RemoveTagsFromResource",
    ]
    resources = [
      "${local.arn.rds}:db:${local.db_instance_identifier}",
      "${local.arn.rds}:subgrp:epm-demo-db",
      "${local.arn.rds}:pg:default.postgres17",
      "${local.arn.rds}:og:default:postgres-17",
    ]
  }

  statement {
    sid = "ManageRdsManagedSecret"
    actions = [
      "secretsmanager:CreateSecret", "secretsmanager:TagResource", "secretsmanager:RotateSecret",
      "secretsmanager:CancelRotateSecret", "secretsmanager:DeleteSecret",
    ]
    resources = [local.rds_managed_secret_arn]
  }

  statement {
    sid = "ManageCache"
    actions = [
      "elasticache:CreateReplicationGroup", "elasticache:DeleteReplicationGroup", "elasticache:ModifyReplicationGroup",
      "elasticache:CreateCacheSubnetGroup", "elasticache:DeleteCacheSubnetGroup", "elasticache:ModifyCacheSubnetGroup",
      "elasticache:AddTagsToResource", "elasticache:RemoveTagsFromResource",
    ]
    resources = [
      "${local.arn.elasticache}:replicationgroup:epm-demo-cache",
      "${local.arn.elasticache}:cluster:epm-demo-cache-*",
      "${local.arn.elasticache}:subnetgroup:epm-demo-cache",
      "${local.arn.elasticache}:parametergroup:default.valkey8",
    ]
  }
}

data "aws_iam_policy_document" "infra_service_linked_roles" {
  statement {
    sid       = "CreateServiceLinkedRoles"
    actions   = ["iam:CreateServiceLinkedRole"]
    resources = ["${local.iam_arn}:role/aws-service-role/*"]

    condition {
      test     = "StringEquals"
      variable = "iam:AWSServiceName"
      values = [
        "ecs.amazonaws.com", "elasticloadbalancing.amazonaws.com", "rds.amazonaws.com",
        "elasticache.amazonaws.com", "ops.apigateway.amazonaws.com",
      ]
    }
  }
}
