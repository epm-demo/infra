locals {
  autoscaled_services = toset([for name, service in local.ecs_services : name if service.autoscaled])
  scalable_target_arn = "${local.arn.application-autoscaling}:scalable-target/*"
}

data "aws_iam_policy_document" "ecs_service_autoscaling_apply" {
  for_each = local.autoscaled_services

  statement {
    sid       = "RegisterOwnScalableTarget"
    actions   = ["application-autoscaling:RegisterScalableTarget"]
    resources = [local.scalable_target_arn]

    condition {
      test     = "StringEquals"
      variable = "application-autoscaling:service-namespace"
      values   = ["ecs"]
    }

    condition {
      test     = "StringEquals"
      variable = "application-autoscaling:scalable-dimension"
      values   = ["ecs:service:DesiredCount"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Service"
      values   = [each.key]
    }
  }

  statement {
    sid       = "TagNewScalableTarget"
    actions   = ["application-autoscaling:TagResource"]
    resources = [local.scalable_target_arn]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestTag/Service"
      values   = [each.key]
    }

    condition {
      test     = "Null"
      variable = "aws:ResourceTag/Service"
      values   = ["true"]
    }
  }

  statement {
    sid = "ManageOwnScalableTarget"
    actions = [
      "application-autoscaling:RegisterScalableTarget", "application-autoscaling:DeregisterScalableTarget",
      "application-autoscaling:PutScalingPolicy", "application-autoscaling:DeleteScalingPolicy",
    ]
    resources = [local.scalable_target_arn]

    condition {
      test     = "StringEquals"
      variable = "application-autoscaling:service-namespace"
      values   = ["ecs"]
    }

    condition {
      test     = "StringEquals"
      variable = "application-autoscaling:scalable-dimension"
      values   = ["ecs:service:DesiredCount"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/Service"
      values   = [each.key]
    }
  }

  statement {
    sid       = "RetagOwnScalableTarget"
    actions   = ["application-autoscaling:TagResource", "application-autoscaling:UntagResource"]
    resources = [local.scalable_target_arn]

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/Service"
      values   = [each.key]
    }
  }

  statement {
    sid       = "ManageOwnTargetTrackingAlarms"
    actions   = ["cloudwatch:PutMetricAlarm", "cloudwatch:DeleteAlarms"]
    resources = ["${local.arn.cloudwatch}:alarm:TargetTracking-service/epm-demo/epm-demo-${each.key}-*"]
  }
}

resource "aws_iam_policy" "ecs_service_autoscaling_apply" {
  for_each = local.autoscaled_services

  name        = "epm-demo-ci-${each.key}-apply-autoscaling"
  description = "ECS CPU target tracking writes for epm-demo-ci-${each.key}-apply (kept apart to stay under the inline policy size limit)."
  policy      = data.aws_iam_policy_document.ecs_service_autoscaling_apply[each.key].json
}

resource "aws_iam_role_policy_attachment" "ecs_service_autoscaling_apply" {
  for_each = local.autoscaled_services

  role       = aws_iam_role.ci["${each.key}-apply"].name
  policy_arn = aws_iam_policy.ecs_service_autoscaling_apply[each.key].arn
}
