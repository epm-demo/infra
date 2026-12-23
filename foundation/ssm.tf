locals {
  cognito_issuer_prefix = "https://cognito-idp.${local.region}.amazonaws.com"

  contract_parameters = merge(
    {
      "vpc/id"                             = aws_vpc.main.id
      "vpc/cidr"                           = aws_vpc.main.cidr_block
      "subnets/public"                     = join(",", local.public_subnet_ids)
      "subnets/private"                    = join(",", local.private_subnet_ids)
      "ecs/cluster-name"                   = aws_ecs_cluster.main.name
      "ecs/cluster-arn"                    = aws_ecs_cluster.main.arn
      "sns/events-topic-arn"               = aws_sns_topic.events.arn
      "sns/alarms-topic-arn"               = aws_sns_topic.alarms.arn
      "alb/listener-arn"                   = aws_lb_listener.http.arn
      "alb/arn-suffix"                     = aws_lb.main.arn_suffix
      "apigw/api-id"                       = aws_apigatewayv2_api.main.id
      "apigw/api-endpoint"                 = aws_apigatewayv2_api.main.api_endpoint
      "apigw/api-domain"                   = trimprefix(aws_apigatewayv2_api.main.api_endpoint, "https://")
      "apigw/vpc-link-id"                  = aws_apigatewayv2_vpc_link.main.id
      "cognito/customers/pool-id"          = aws_cognito_user_pool.customers.id
      "cognito/customers/pool-arn"         = aws_cognito_user_pool.customers.arn
      "cognito/customers/issuer"           = "${local.cognito_issuer_prefix}/${aws_cognito_user_pool.customers.id}"
      "cognito/customers/hosted-ui-domain" = "${aws_cognito_user_pool_domain.customers.domain}.auth.${local.region}.amazoncognito.com"
      "cognito/erp/pool-id"                = aws_cognito_user_pool.erp.id
      "cognito/erp/pool-arn"               = aws_cognito_user_pool.erp.arn
      "cognito/erp/issuer"                 = "${local.cognito_issuer_prefix}/${aws_cognito_user_pool.erp.id}"
      "cognito/erp/token-endpoint"         = local.erp_token_endpoint
      "rds/endpoint"                       = aws_db_instance.main.address
      "rds/port"                           = tostring(aws_db_instance.main.port)
      "rds/master-secret-arn"              = aws_db_instance.main.master_user_secret[0].secret_arn
      "rds/resource-id"                    = aws_db_instance.main.resource_id
      "cache/endpoint"                     = aws_elasticache_replication_group.main.primary_endpoint_address
      "cache/port"                         = tostring(aws_elasticache_replication_group.main.port)
    },
    {
      for group in ["alb", "supply-task", "storefront-task", "notification-task", "report-lambda", "dbadmin-task"] :
      "sg/${group}" => aws_security_group.main[group].id
    },
  )
}

resource "aws_ssm_parameter" "contract" {
  for_each = local.contract_parameters

  name  = "/epm-demo/foundation/${each.key}"
  type  = "String"
  value = each.value
}
