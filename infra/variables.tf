variable "applied_repos" {
  description = "The repos that get previews, by name"
  type = map(object({
    expiry_days    = optional(number, 3)
    github_subject = string # gh api repos/<OWNER>/<REPO>/actions/oidc/customization/sub --jq .sub_claim_prefix
    spa            = optional(bool, false)
  }))
  validation {
    condition = alltrue(
      # [for repo in var.applied_repos: repo["expiry_days"] > 0 ? true : false] # older more readable loop
      [for repo in var.applied_repos : repo.expiry_days > 0 && floor(repo.expiry_days) == repo.expiry_days]
    )
    error_message = "expiry_days must be a whole number > 0"
  }
  # The name goes in the hostname and the role name. 53 is the longest that fits in both.
  validation {
    condition     = alltrue([for name in keys(var.applied_repos) : can(regex("^[a-z0-9]([a-z0-9-]{0,51}[a-z0-9])?$", name))])
    error_message = "Names in applied_repos can only use lowercase letters, numbers and dashes, can't start or end with a dash, and can be up to 53 characters long."
  }
}

variable "domain" {
  type        = string
  description = "Domain the previews live under, e.g. previews.website.com"
}

variable "create_github_provider" {
  type        = bool
  default     = true
  description = "Set to false if the AWS account already has a GitHub Actions login provider"
}
