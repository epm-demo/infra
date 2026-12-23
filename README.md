# infra

Shared Terraform for the supplier ordering platform (AWS `eu-north-1`). Each service keeps what it owns in its own `terraform/` folder; this repository holds what they share.

## Structure

| Folder | What | State key (bucket `epm-demo-terraform-state`) | Applied by |
|---|---|---|---|
| `bootstrap/` | CI trust root: the GitHub OIDC roles `epm-demo-ci-<repo>-<plan\|apply\|deploy>`, the shared deny policy `epm-demo-ci-apply-guard`, and the permissions boundaries `epm-demo-ci-boundary-<supply\|storefront\|notification\|report\|foundation>` | `epm-demo/bootstrap/terraform.tfstate` | an administrator, manually, once (and again only to change CI permissions) |
| `foundation/` | VPC (no NAT), security groups, S3/DynamoDB gateway endpoints and an SNS interface endpoint, ECS cluster, HTTP API + VPC link, internal ALB, two Cognito pools (customers, ERP), PostgreSQL, Valkey, SNS topics, the ALB 5xx alarm, the one-off `epm-demo-dbadmin` task, and the SSM contract under `/epm-demo/foundation/*` | `epm-demo/terraform.tfstate` | CI: plan on pull request, apply on push to `develop` |
| `scripts/` | Operations: `db-bootstrap.sh` (one-off, see "Apply order"), `cost-guard.sh` (projects spend over a time window and compares it with the budget; read-only) | - | an administrator |

Pre-existing resources are only referenced, never managed: the ECR repositories, the buckets `epm-demo-lambda-artifacts` and `epm-demo-terraform-state`, the roles `epm-demo-github-ecr-push` and `epm-demo-github-report-upload`, the GitHub OIDC provider, the secret `epm-demo/anthropic-api-key` (metadata only), the secret `epm-demo/telegram-bot-token` (owner-created; only the notification task reads it), the SES identities, the budget and the default VPC.

Services read the foundation only through SSM parameters under `/epm-demo/foundation/`; the list is the contract and must not be renamed without updating every consumer.

## Running Terraform locally

Terraform runs in Docker; nothing is installed on the workstation.

```sh
eval "$(aws configure export-credentials --profile epm-demo --format env)"
docker run --rm -e AWS_ACCESS_KEY_ID -e AWS_SECRET_ACCESS_KEY -e AWS_SESSION_TOKEN -e AWS_REGION=eu-north-1 \
  -e TF_VAR_sender_email \
  -v "$PWD/bootstrap":/work -w /work hashicorp/terraform:1.17.3 <init|plan|apply>
```

## Bootstrap procedure (once)

1. Check `bootstrap/terraform.tfvars`: the organization id and every repository id (`gh api repos/epm-demo/<repo> --jq .id`). The roles trust the immutable OIDC subject `repo:epm-demo@<org id>/<repo>@<repo id>:<context>`.
2. Set the verified SES sender identity outside git: `export TF_VAR_sender_email=...`, or a gitignored `bootstrap/local.auto.tfvars`.
3. `init`, `plan`, review, `apply` in `bootstrap/` with the administrator profile. Expect only IAM roles, their inline policies and the managed policies above.
4. Store the role ARNs from `terraform output ci_role_arns` as GitHub secrets, never as variables or in files. The service repositories are public and variables show in Actions logs. Pipe each value into `gh secret set NAME -R epm-demo/<repo> [--env development] --body "..."` so it never prints:
   - every repository: `AWS_TF_PLAN_ROLE_ARN`, `AWS_TF_APPLY_ROLE_ARN`;
   - supply, storefront, notification, report, storefront-web: a `development` environment limited to the `develop` branch, with `AWS_DEPLOY_ROLE_ARN`.
5. Trust contexts: plan roles accept `pull_request`, apply roles accept `ref:refs/heads/develop`, deploy roles accept `environment:development`. A workflow job that declares an environment gets the environment in its subject, so apply jobs must not declare one.

CI can never change the bootstrap: every apply role is denied writes to `role/epm-demo-ci-*` and `policy/epm-demo-ci-*`, and can write only its own state key.

## Apply order

1. `bootstrap/` (manual, above).
2. `foundation/` through a pull request into `develop`: the plan runs on the PR, the merge applies.
3. `scripts/db-bootstrap.sh` once, after the first foundation apply: it creates the `report` database and the IAM-authenticated `report` user.
   ```sh
   AWS_PROFILE=epm-demo scripts/db-bootstrap.sh
   ```
4. Service repositories, each through its own pipeline: storefront-web, supply, storefront, notification, report. Each fails fast if a foundation parameter it needs is missing.

## Destroy path (documented only; not run)

1. Pull request in this repository: `deletion_protection = false` on `aws_db_instance.main` and `deletion_protection = "INACTIVE"` on both Cognito pools. Merge and let CI apply.
2. With the administrator profile and Docker Terraform, destroy in this order: report (Lambda network interfaces can hold the security group for about 20 minutes), notification, storefront, supply, storefront-web, then `foundation/`, then `bootstrap/` last (it is the trust root the others' pipelines need).
3. Manual clean-up: the secrets `epm-demo/e2e/customer-main`, `epm-demo/e2e/customer-stranger` and `epm-demo/e2e/erp-operator` (`aws secretsmanager delete-secret --recovery-window-in-days 7`), the GitHub `development` environments and the role secrets, and any leftover `epm-demo-*` task definition revisions (Terraform deregisters only the revisions it registered).
4. Never destroyed: the pre-existing resources listed above. State objects stay in the versioned state bucket as history.
