variable "aws_region" {
  description = "aws region name"
  type        = string
}

variable "applied_repos" {
  type = map(object({
    expiry_days    = optional(number, 3)
    github_subject = string # gh api repos/<OWNER>/<REPO>/actions/oidc/customization/sub --jq .sub_claim_prefix
    spa            = optional(bool, false)
  }))
  validation {
    condition = alltrue(
      # [for repo in var.applied_repos: repo["expiry_days"] > 0 ? true : false] # older more readable loop
      [for repo in var.applied_repos : repo.expiry_days > 0]
    )
    error_message = "expiry_days must be a whole number > 0"
  }
}

variable "domain" {
  type        = string
  description = "Domain the previews live under, e.g. previews.website.com"
}