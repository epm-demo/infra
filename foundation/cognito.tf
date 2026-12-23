resource "aws_cognito_user_pool" "customers" {
  name                = "${local.name}-customers"
  user_pool_tier      = "LITE"
  deletion_protection = "ACTIVE"
  mfa_configuration   = "OFF"

  admin_create_user_config {
    allow_admin_create_user_only = true
  }

  username_configuration {
    case_sensitive = false
  }

  email_configuration {
    email_sending_account = "COGNITO_DEFAULT"
  }

  account_recovery_setting {
    recovery_mechanism {
      name     = "verified_email"
      priority = 1
    }
  }

  tags = { Pool = "customers" }
}

resource "aws_cognito_user_pool_domain" "customers" {
  domain                = "${local.name}-store"
  user_pool_id          = aws_cognito_user_pool.customers.id
  managed_login_version = 1
}

resource "aws_cognito_user_pool" "erp" {
  name                = "${local.name}-erp"
  user_pool_tier      = "LITE"
  deletion_protection = "ACTIVE"
  mfa_configuration   = "OFF"

  admin_create_user_config {
    allow_admin_create_user_only = true
  }

  username_configuration {
    case_sensitive = false
  }

  account_recovery_setting {
    recovery_mechanism {
      name     = "admin_only"
      priority = 1
    }
  }

  tags = { Pool = "erp" }
}

resource "aws_cognito_user_pool_domain" "erp" {
  domain                = "${local.name}-erp"
  user_pool_id          = aws_cognito_user_pool.erp.id
  managed_login_version = 1
}

locals {
  erp_token_endpoint = "https://${aws_cognito_user_pool_domain.erp.domain}.auth.${local.region}.amazoncognito.com/oauth2/token"
}
