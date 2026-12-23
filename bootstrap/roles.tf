locals {
  ci_role_policies = {
    "infra-plan"          = data.aws_iam_policy_document.infra_plan.json
    "infra-apply"         = data.aws_iam_policy_document.infra_apply.json
    "supply-plan"         = data.aws_iam_policy_document.ecs_service_plan["supply"].json
    "supply-apply"        = data.aws_iam_policy_document.ecs_service_apply["supply"].json
    "supply-deploy"       = data.aws_iam_policy_document.ecs_service_deploy["supply"].json
    "storefront-plan"     = data.aws_iam_policy_document.ecs_service_plan["storefront"].json
    "storefront-apply"    = data.aws_iam_policy_document.ecs_service_apply["storefront"].json
    "storefront-deploy"   = data.aws_iam_policy_document.ecs_service_deploy["storefront"].json
    "notification-plan"   = data.aws_iam_policy_document.ecs_service_plan["notification"].json
    "notification-apply"  = data.aws_iam_policy_document.ecs_service_apply["notification"].json
    "notification-deploy" = data.aws_iam_policy_document.ecs_service_deploy["notification"].json
    "report-plan"         = data.aws_iam_policy_document.report_plan.json
    "report-apply"        = data.aws_iam_policy_document.report_apply.json
    "report-deploy"       = data.aws_iam_policy_document.report_deploy.json
    "web-plan"            = data.aws_iam_policy_document.web_plan.json
    "web-apply"           = data.aws_iam_policy_document.web_apply.json
    "web-deploy"          = data.aws_iam_policy_document.web_deploy.json
  }
}

data "aws_iam_policy_document" "ci_trust" {
  for_each = local.ci_roles

  statement {
    sid     = "GitHubActionsOidc"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [data.aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values = [format(
        "repo:%s@%d/%s@%d:%s",
        var.github_organization.name,
        var.github_organization.id,
        each.value.repository,
        var.github_repository_ids[each.value.repository],
        each.value.subject,
      )]
    }
  }
}

resource "aws_iam_role" "ci" {
  for_each = local.ci_roles

  name                 = "epm-demo-ci-${each.key}"
  description          = "GitHub Actions ${each.value.repository} (${each.value.subject})"
  assume_role_policy   = data.aws_iam_policy_document.ci_trust[each.key].json
  max_session_duration = 3600
}

resource "aws_iam_role_policy" "ci" {
  for_each = local.ci_roles

  name   = "ci"
  role   = aws_iam_role.ci[each.key].id
  policy = local.ci_role_policies[each.key]
}

resource "aws_iam_policy" "apply_guard" {
  name        = "epm-demo-ci-apply-guard"
  description = "Explicit denies shared by every Terraform apply role: trust root, pre-existing resources, default VPC, paid egress."
  policy      = data.aws_iam_policy_document.apply_guard.json
}

resource "aws_iam_role_policy_attachment" "apply_guard" {
  for_each = toset([for key in keys(local.ci_roles) : key if endswith(key, "-apply")])

  role       = aws_iam_role.ci[each.key].name
  policy_arn = aws_iam_policy.apply_guard.arn
}
