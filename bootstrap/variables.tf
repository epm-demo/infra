variable "github_organization" {
  description = "GitHub organization that owns the repositories; the id is part of the immutable OIDC subject."
  type = object({
    name = string
    id   = number
  })
}

variable "github_repository_ids" {
  description = "GitHub repository ids by repository name, used in the immutable OIDC subject."
  type        = map(number)

  validation {
    condition = alltrue([
      for repository in ["infra", "supply", "storefront", "notification", "report", "storefront-web"] :
      contains(keys(var.github_repository_ids), repository)
    ])
    error_message = "github_repository_ids must contain infra, supply, storefront, notification, report and storefront-web."
  }
}

variable "sender_email" {
  description = "Verified SES identity that notification sends email from."
  type        = string
}
