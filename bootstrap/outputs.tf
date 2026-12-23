output "ci_role_arns" {
  description = "Role ARNs to store as GitHub repository and environment variables (never commit them)."
  value       = { for key, role in aws_iam_role.ci : key => role.arn }
}

output "boundary_arns" {
  description = "Permissions boundary ARNs that service apply roles must attach to every role they create."
  value       = { for key, policy in aws_iam_policy.boundary : key => policy.arn }
}
