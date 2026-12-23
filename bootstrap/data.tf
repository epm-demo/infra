data "aws_caller_identity" "current" {}

data "aws_region" "current" {}

data "aws_iam_openid_connect_provider" "github" {
  url = "https://token.actions.githubusercontent.com"
}

data "aws_iam_role" "preexisting" {
  for_each = toset(["epm-demo-github-ecr-push", "epm-demo-github-report-upload"])

  name = each.key
}

data "aws_ecr_repository" "service" {
  for_each = local.ecs_services

  name = "epm-demo/${each.key}"
}

data "aws_s3_bucket" "terraform_state" {
  bucket = "epm-demo-terraform-state"
}

data "aws_s3_bucket" "lambda_artifacts" {
  bucket = "epm-demo-lambda-artifacts"
}

data "aws_secretsmanager_secret" "anthropic_api_key" {
  name = "epm-demo/anthropic-api-key"
}

data "aws_sesv2_email_identity" "sender" {
  email_identity = var.sender_email
}

data "aws_vpc" "default" {
  default = true
}

data "aws_security_group" "launch_wizard" {
  name   = "launch-wizard-1"
  vpc_id = data.aws_vpc.default.id
}

data "aws_internet_gateway" "default" {
  filter {
    name   = "attachment.vpc-id"
    values = [data.aws_vpc.default.id]
  }
}

data "aws_kms_alias" "secretsmanager" {
  name = "alias/aws/secretsmanager"
}
