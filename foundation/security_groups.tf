locals {
  security_groups = {
    vpclink           = "API Gateway VPC link to the internal ALB"
    alb               = "Internal ALB behind the API Gateway VPC link"
    supply-task       = "supply Fargate tasks"
    storefront-task   = "storefront Fargate tasks"
    notification-task = "notification Fargate tasks"
    report-lambda     = "report Lambda network interfaces"
    dbadmin-task      = "One-off database administration task"
    rds               = "PostgreSQL"
    cache             = "Valkey cache"
    endpoints         = "Interface VPC endpoints"
  }

  security_group_links = {
    "vpclink-to-alb"             = { from = "vpclink", to = "alb", port = 80 }
    "alb-to-supply-task"         = { from = "alb", to = "supply-task", port = 8080 }
    "alb-to-storefront-task"     = { from = "alb", to = "storefront-task", port = 8080 }
    "alb-to-notification-task"   = { from = "alb", to = "notification-task", port = 8081 }
    "supply-task-to-rds"         = { from = "supply-task", to = "rds", port = 5432 }
    "report-lambda-to-rds"       = { from = "report-lambda", to = "rds", port = 5432 }
    "dbadmin-task-to-rds"        = { from = "dbadmin-task", to = "rds", port = 5432 }
    "storefront-task-to-cache"   = { from = "storefront-task", to = "cache", port = 6379 }
    "report-lambda-to-endpoints" = { from = "report-lambda", to = "endpoints", port = 443 }
  }

  internet_egress_groups = toset(["supply-task", "storefront-task", "notification-task", "dbadmin-task"])
}

resource "aws_security_group" "main" {
  for_each = local.security_groups

  name        = "${local.name}-${each.key}"
  description = each.value
  vpc_id      = aws_vpc.main.id

  tags = { Name = "${local.name}-${each.key}" }
}

resource "aws_vpc_security_group_ingress_rule" "link" {
  for_each = local.security_group_links

  security_group_id            = aws_security_group.main[each.value.to].id
  referenced_security_group_id = aws_security_group.main[each.value.from].id
  ip_protocol                  = "tcp"
  from_port                    = each.value.port
  to_port                      = each.value.port
  description                  = "From ${each.value.from}"
}

resource "aws_vpc_security_group_egress_rule" "link" {
  for_each = local.security_group_links

  security_group_id            = aws_security_group.main[each.value.from].id
  referenced_security_group_id = aws_security_group.main[each.value.to].id
  ip_protocol                  = "tcp"
  from_port                    = each.value.port
  to_port                      = each.value.port
  description                  = "To ${each.value.to}"
}

resource "aws_vpc_security_group_egress_rule" "internet" {
  for_each = local.internet_egress_groups

  security_group_id = aws_security_group.main[each.key].id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
  description       = "ECR, AWS APIs, Cognito JWKS and third-party APIs through the internet gateway"
}

resource "aws_vpc_security_group_egress_rule" "report_lambda_to_s3" {
  security_group_id = aws_security_group.main["report-lambda"].id
  prefix_list_id    = aws_vpc_endpoint.gateway["s3"].prefix_list_id
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  description       = "S3 through the gateway endpoint"
}

resource "aws_vpc_security_group_ingress_rule" "endpoints_from_vpc" {
  security_group_id = aws_security_group.main["endpoints"].id
  cidr_ipv4         = local.vpc_cidr
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  description       = "HTTPS from the VPC (private DNS routes every caller here)"
}
