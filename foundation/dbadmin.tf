resource "aws_cloudwatch_log_group" "dbadmin" {
  name              = "/ecs/${local.name}-dbadmin"
  retention_in_days = 7
}

data "aws_iam_policy_document" "dbadmin_trust" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }
  }
}

data "aws_iam_policy_document" "dbadmin_execution" {
  statement {
    sid       = "ReadMasterSecret"
    actions   = ["secretsmanager:GetSecretValue"]
    resources = [aws_db_instance.main.master_user_secret[0].secret_arn]
  }

  statement {
    sid       = "WriteLogs"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${aws_cloudwatch_log_group.dbadmin.arn}:*"]
  }
}

resource "aws_iam_role" "dbadmin_execution" {
  name                 = "${local.name}-dbadmin-exec"
  description          = "Execution role of the one-off epm-demo-dbadmin task"
  assume_role_policy   = data.aws_iam_policy_document.dbadmin_trust.json
  permissions_boundary = "arn:aws:iam::${local.account_id}:policy/epm-demo-ci-boundary-foundation"
}

resource "aws_iam_role_policy" "dbadmin_execution" {
  name   = "execution"
  role   = aws_iam_role.dbadmin_execution.id
  policy = data.aws_iam_policy_document.dbadmin_execution.json
}

resource "aws_ecs_task_definition" "dbadmin" {
  family                   = "${local.name}-dbadmin"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 256
  memory                   = 512
  execution_role_arn       = aws_iam_role.dbadmin_execution.arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  container_definitions = jsonencode([{
    name       = "dbadmin"
    image      = "public.ecr.aws/docker/library/postgres:17-alpine"
    essential  = true
    entryPoint = ["sh", "-c"]
    command    = ["printf '%s\\n' \"$BOOTSTRAP_SQL\" | psql --no-psqlrc --set ON_ERROR_STOP=1 --echo-errors"]
    environment = [
      { name = "PGHOST", value = aws_db_instance.main.address },
      { name = "PGPORT", value = tostring(aws_db_instance.main.port) },
      { name = "PGDATABASE", value = aws_db_instance.main.db_name },
      { name = "PGSSLMODE", value = "require" },
      { name = "BOOTSTRAP_SQL", value = file("${path.module}/sql/db-bootstrap.sql") },
    ]
    secrets = [
      { name = "PGUSER", valueFrom = "${aws_db_instance.main.master_user_secret[0].secret_arn}:username::" },
      { name = "PGPASSWORD", valueFrom = "${aws_db_instance.main.master_user_secret[0].secret_arn}:password::" },
    ]
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        awslogs-group         = aws_cloudwatch_log_group.dbadmin.name
        awslogs-region        = local.region
        awslogs-stream-prefix = "dbadmin"
      }
    }
  }])
}
