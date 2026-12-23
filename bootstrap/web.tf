data "aws_iam_policy_document" "web_plan" {
  source_policy_documents = [
    data.aws_iam_policy_document.ci_read["web"].json,
    data.aws_iam_policy_document.state_read["web"].json,
    data.aws_iam_policy_document.web_bucket_read.json,
  ]
}

data "aws_iam_policy_document" "web_bucket_read" {
  statement {
    sid       = "ReadSiteBucketConfiguration"
    actions   = ["s3:GetBucket*", "s3:GetLifecycleConfiguration", "s3:GetEncryptionConfiguration", "s3:GetAccelerateConfiguration", "s3:GetReplicationConfiguration", "s3:GetIntelligentTieringConfiguration", "s3:ListBucket"]
    resources = [local.web_site_bucket_arn]
  }
}

data "aws_iam_policy_document" "web_apply" {
  source_policy_documents = [
    data.aws_iam_policy_document.ci_read["web"].json,
    data.aws_iam_policy_document.state_write["web"].json,
    data.aws_iam_policy_document.web_resources_apply.json,
  ]
}

data "aws_iam_policy_document" "web_resources_apply" {
  statement {
    sid       = "ManageSiteBucket"
    actions   = local.s3_bucket_admin_actions
    resources = [local.web_site_bucket_arn]
  }

  statement {
    sid = "ManageDistributions"
    actions = [
      "cloudfront:CreateDistribution", "cloudfront:CreateDistributionWithTags", "cloudfront:UpdateDistribution",
      "cloudfront:DeleteDistribution", "cloudfront:TagResource", "cloudfront:UntagResource",
    ]
    resources = ["${local.cloudfront_arn}:distribution/*"]
  }

  statement {
    sid = "ManageSiteFunctions"
    actions = [
      "cloudfront:CreateFunction", "cloudfront:UpdateFunction", "cloudfront:DeleteFunction", "cloudfront:PublishFunction",
      "cloudfront:TagResource", "cloudfront:UntagResource",
    ]
    resources = ["${local.cloudfront_arn}:function/epm-demo-web-*"]
  }

  statement {
    sid       = "ManageOriginAccessControls"
    actions   = ["cloudfront:CreateOriginAccessControl", "cloudfront:UpdateOriginAccessControl", "cloudfront:DeleteOriginAccessControl"]
    resources = ["${local.cloudfront_arn}:origin-access-control/*"]
  }

  statement {
    sid       = "ManageClientsInCustomerPool"
    actions   = ["cognito-idp:CreateUserPoolClient", "cognito-idp:UpdateUserPoolClient", "cognito-idp:DeleteUserPoolClient"]
    resources = ["${local.arn.cognito-idp}:userpool/*"]

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/Pool"
      values   = ["customers"]
    }
  }

  statement {
    sid       = "WriteWebParameters"
    actions   = ["ssm:PutParameter", "ssm:DeleteParameter", "ssm:AddTagsToResource", "ssm:RemoveTagsFromResource"]
    resources = ["${local.arn.ssm}:parameter/epm-demo/storefront-web/*"]
  }
}

data "aws_iam_policy_document" "web_deploy" {
  statement {
    sid       = "ListSiteBucket"
    actions   = ["s3:ListBucket"]
    resources = [local.web_site_bucket_arn]
  }

  statement {
    sid       = "SyncSiteObjects"
    actions   = ["s3:PutObject", "s3:DeleteObject"]
    resources = ["${local.web_site_bucket_arn}/*"]
  }

  statement {
    sid       = "InvalidateSiteCache"
    actions   = ["cloudfront:CreateInvalidation", "cloudfront:GetInvalidation"]
    resources = ["${local.cloudfront_arn}:distribution/*"]
  }

  statement {
    sid     = "ReadBuildConfiguration"
    actions = ["ssm:GetParameter", "ssm:GetParameters", "ssm:GetParametersByPath"]
    resources = [
      "${local.arn.ssm}:parameter/epm-demo/foundation/cognito/customers",
      "${local.arn.ssm}:parameter/epm-demo/foundation/cognito/customers/*",
      "${local.arn.ssm}:parameter/epm-demo/storefront-web",
      "${local.arn.ssm}:parameter/epm-demo/storefront-web/*",
    ]
  }
}
