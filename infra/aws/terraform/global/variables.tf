variable "aws_region" {
  description = "AWS region for all resources."
  type        = string
  default     = "us-east-1"
}

variable "app_name" {
  description = "Application name used in resource naming."
  type        = string
  default     = "recruiterreply"
}

variable "tags" {
  description = "Additional tags applied to all resources."
  type        = map(string)
  default     = {}
}

variable "cloudwatch_budget_notification_email" {
  description = "Owner-approved email that must confirm AWS Budgets notifications."
  type        = string

  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.cloudwatch_budget_notification_email))
    error_message = "Provide a valid owner-approved budget notification email address."
  }
}

variable "github_repo" {
  description = "GitHub repo allowed to assume the deploy role, as \"owner/repo\"."
  type        = string
  default     = "moojjoo/recruiterreply"
}

variable "github_actions_ec2_instance_id" {
  description = "Shared EC2 instance targeted by GitHub Actions SSM deployment commands."
  type        = string
  default     = "i-0dbe396e361ea6d56"

  validation {
    condition     = can(regex("^i-[0-9a-f]+$", var.github_actions_ec2_instance_id))
    error_message = "github_actions_ec2_instance_id must be an EC2 instance ID."
  }
}

variable "create_frontend_buckets" {
  description = "Whether to create frontend S3 buckets for static app hosting."
  type        = bool
  default     = true
}

variable "frontend_bucket_names" {
  description = "Map of environment label (dev/test/prod) to S3 bucket name for frontend builds."
  type        = map(string)
  default     = {}
}

variable "enable_private_dev_distribution" {
  description = "Explicitly enable Dev only after its private authentication gateway is attached."
  type        = bool
  default     = false
}

variable "enable_private_test_distribution" {
  description = "Explicitly enable Test only after its private authentication gateway is attached."
  type        = bool
  default     = false
}

variable "enable_private_test_api_routing" {
  description = "Route Test API requests through its authenticated CloudFront distribution."
  type        = bool
  default     = false
}

variable "enable_private_dev_api_routing" {
  description = "Route Dev /api/* through its authenticated CloudFront distribution."
  type        = bool
  default     = false
}

variable "create_bff_session_infrastructure" {
  description = "Create opt-in per-environment BFF session tables and KMS keys. Requires a reviewed plan before enabling."
  type        = bool
  default     = false
}

variable "bff_session_environments" {
  description = "Environments for the BFF session infrastructure when explicitly enabled."
  type        = set(string)
  default     = ["dev", "test", "prod"]
}

variable "enable_cognito_bff" {
  description = "Create explicit Dev/Test Cognito API resource servers and confidential BFF/machine clients. Requires reviewed inputs and plan."
  type        = bool
  default     = false
}

variable "enable_application_identity" {
  description = "Create separate application-owned Cognito pools and hosted domains for Dev/Test BFF authentication."
  type        = bool
  default     = false
}

variable "application_identity_environments" {
  description = "Environments whose application-owned Cognito pool may be provisioned."
  type        = set(string)
  default     = ["dev"]

  validation {
    condition     = length(var.application_identity_environments) > 0 && alltrue([for env in var.application_identity_environments : contains(["dev", "test"], env)])
    error_message = "Application identity may target only dev and test."
  }
}

variable "application_identity_cognito_domain_prefixes" {
  description = "Unique Cognito hosted-login domain prefixes for application identity, distinct from perimeter prefixes."
  type        = map(string)
  default     = {}
}

variable "application_identity_callback_urls" {
  description = "Application Cognito callback URLs keyed by environment."
  type        = map(list(string))
  default     = {}
}

variable "application_identity_logout_urls" {
  description = "Application Cognito logout URLs keyed by environment."
  type        = map(list(string))
  default     = {}
}

variable "cognito_bff_environments" {
  description = "Cognito BFF environments to provision."
  type        = set(string)
  default     = ["dev", "test"]

  validation {
    condition     = length(var.cognito_bff_environments) > 0 && alltrue([for env in var.cognito_bff_environments : contains(["dev", "test"], env)])
    error_message = "Cognito BFF provisioning may target only dev and test."
  }
}

variable "cognito_bff_user_pool_ids" {
  description = "Existing Cognito user pool IDs keyed by environment."
  type        = map(string)
  default     = {}
}

variable "cognito_bff_resource_identifiers" {
  description = "Environment-specific Cognito API audience/resource identifiers."
  type        = map(string)
  default     = {}
}

variable "cognito_bff_callback_urls" {
  description = "Allowed BFF callback URLs keyed by environment."
  type        = map(list(string))
  default     = {}
}

variable "cognito_bff_logout_urls" {
  description = "Allowed BFF logout URLs keyed by environment."
  type        = map(list(string))
  default     = {}
}

variable "cognito_bff_supported_identity_providers" {
  description = "Identity providers enabled on each Cognito BFF client. External providers must be configured in the target user pool first."
  type        = map(list(string))
  default     = {}
}

variable "cognito_bff_managed_login_branding_environments" {
  description = "Dev-only BFF clients that receive default managed-login branding."
  type        = set(string)
  default     = []

  validation {
    condition = alltrue([
      for env in var.cognito_bff_managed_login_branding_environments : env == "dev"
    ])
    error_message = "Managed BFF login branding may target only Dev."
  }
}
