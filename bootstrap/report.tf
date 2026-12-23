data "aws_iam_policy_document" "report_plan" {
  source_policy_documents = [
    data.aws_iam_policy_document.ci_read["report"].json,
    data.aws_iam_policy_document.state_read["report"].json,
    data.aws_iam_policy_document.report_bucket_read.json,
  ]
}

data "aws_iam_policy_document" "report_bucket_read" {
  statement {
    sid       = "ReadReportBucketConfiguration"
    actions   = ["s3:GetBucket*", "s3:GetLifecycleConfiguration", "s3:GetEncryptionConfiguration", "s3:GetAccelerateConfiguration", "s3:GetReplicationConfiguration", "s3:GetIntelligentTieringConfiguration", "s3:ListBucket"]
    resources = [local.report_pdf_bucket_arn]
  }

  statement {
    sid       = "ReadArtifactsBucketLocation"
    actions   = ["s3:GetBucketLocation", "s3:ListBucket"]
    resources = [data.aws_s3_bucket.lambda_artifacts.arn]
  }
}

data "aws_iam_policy_document" "report_apply" {
  source_policy_documents = [
    data.aws_iam_policy_document.ci_read["report"].json,
    data.aws_iam_policy_document.state_write["report"].json,
    data.aws_iam_policy_document.runtime_role_admin["report"].json,
    data.aws_iam_policy_document.queue_admin["report"].json,
    data.aws_iam_policy_document.service_operations["report"].json,
    data.aws_iam_policy_document.report_bucket_read.json,
    data.aws_iam_policy_document.report_runtime_apply.json,
  ]
}

data "aws_iam_policy_document" "report_runtime_apply" {
  statement {
    sid       = "ManageReportBucket"
    actions   = local.s3_bucket_admin_actions
    resources = [local.report_pdf_bucket_arn]
  }

  statement {
    sid       = "ReadReportArtifacts"
    actions   = ["s3:GetObject", "s3:GetObjectVersion"]
    resources = ["${data.aws_s3_bucket.lambda_artifacts.arn}/report-lambda/*"]
  }

  statement {
    sid = "ManageReportFunction"
    actions = [
      "lambda:CreateFunction", "lambda:DeleteFunction", "lambda:UpdateFunctionCode", "lambda:UpdateFunctionConfiguration",
      "lambda:PublishVersion", "lambda:TagResource", "lambda:UntagResource",
    ]
    resources = [local.report_function_arn, "${local.report_function_arn}:*"]
  }

  statement {
    sid       = "ManageReportEventSourceMappings"
    actions   = ["lambda:CreateEventSourceMapping", "lambda:UpdateEventSourceMapping", "lambda:DeleteEventSourceMapping"]
    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "lambda:FunctionArn"
      values   = [local.report_function_arn]
    }
  }

  statement {
    sid       = "TagEventSourceMappings"
    actions   = ["lambda:TagResource", "lambda:UntagResource"]
    resources = ["${local.arn.lambda}:event-source-mapping:*"]
  }
}

data "aws_iam_policy_document" "report_deploy" {
  statement {
    sid       = "UpdateReportCode"
    actions   = ["lambda:UpdateFunctionCode", "lambda:PublishVersion", "lambda:GetFunction", "lambda:GetFunctionConfiguration"]
    resources = [local.report_function_arn]
  }

  statement {
    sid       = "ReadReportArtifacts"
    actions   = ["s3:GetObject", "s3:GetObjectVersion"]
    resources = ["${data.aws_s3_bucket.lambda_artifacts.arn}/report-lambda/*"]
  }

  statement {
    sid       = "RecordDeployedArtifactKey"
    actions   = ["ssm:GetParameter", "ssm:PutParameter"]
    resources = ["${local.arn.ssm}:parameter/epm-demo/report/artifact-key"]
  }
}
