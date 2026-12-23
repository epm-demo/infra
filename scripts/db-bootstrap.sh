#!/usr/bin/env bash
# Runs the one-off epm-demo-dbadmin task, which applies foundation/sql/db-bootstrap.sql
# (database "report", IAM-authenticated user "report") as the RDS master user.
# The master password is injected by ECS from the RDS-managed secret; this script never sees it.
#
# Usage: AWS_PROFILE=epm-demo scripts/db-bootstrap.sh
set -euo pipefail

export AWS_REGION="${AWS_REGION:-eu-north-1}"
readonly TASK_FAMILY="epm-demo-dbadmin"
readonly CONTAINER_NAME="dbadmin"
readonly LOG_GROUP="/ecs/epm-demo-dbadmin"

foundation_parameter() {
  aws ssm get-parameter --name "/epm-demo/foundation/$1" --query Parameter.Value --output text
}

start_task() {
  local cluster="$1" subnet="$2" security_group="$3"
  local result
  result=$(aws ecs run-task \
    --cluster "$cluster" \
    --task-definition "$TASK_FAMILY" \
    --launch-type FARGATE \
    --started-by db-bootstrap \
    --network-configuration "awsvpcConfiguration={subnets=[$subnet],securityGroups=[$security_group],assignPublicIp=ENABLED}" \
    --output json)
  local failures
  failures=$(jq -r '.failures | map("\(.arn // "-"): \(.reason)") | join("; ")' <<<"$result")
  if [[ -n "$failures" ]]; then
    echo "run-task failed: $failures" >&2
    exit 1
  fi
  jq -r '.tasks[0].taskArn' <<<"$result"
}

print_task_log() {
  local task_id="$1"
  aws logs get-log-events \
    --log-group-name "$LOG_GROUP" \
    --log-stream-name "$CONTAINER_NAME/$CONTAINER_NAME/$task_id" \
    --start-from-head --query 'events[].message' --output text || echo "(no log stream for task $task_id)"
}

main() {
  local cluster subnet security_group task_arn
  cluster=$(foundation_parameter ecs/cluster-name)
  subnet=$(foundation_parameter subnets/public | cut -d, -f1)
  security_group=$(foundation_parameter sg/dbadmin-task)

  task_arn=$(start_task "$cluster" "$subnet" "$security_group")
  echo "Started $task_arn; waiting for it to stop"
  aws ecs wait tasks-stopped --cluster "$cluster" --tasks "$task_arn"

  local outcome exit_code
  outcome=$(aws ecs describe-tasks --cluster "$cluster" --tasks "$task_arn" \
    --query "tasks[0].{exitCode: containers[?name=='$CONTAINER_NAME'] | [0].exitCode, reason: stoppedReason}" --output json)
  exit_code=$(jq -r '.exitCode // "none"' <<<"$outcome")

  print_task_log "${task_arn##*/}"

  if [[ "$exit_code" != "0" ]]; then
    echo "db-bootstrap failed: exit code $exit_code, stopped reason: $(jq -r '.reason' <<<"$outcome")" >&2
    exit 1
  fi
  echo "db-bootstrap succeeded"
}

main "$@"
