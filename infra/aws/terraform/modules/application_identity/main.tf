terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.0"
    }
  }
}

variable "environment" {
  type = string

  validation {
    condition     = contains(["dev", "test"], var.environment)
    error_message = "Application identity may only target dev or test."
  }
}

variable "domain_prefix" {
  type = string

  validation {
    condition     = can(regex("^[a-z0-9-]{1,63}$", var.domain_prefix))
    error_message = "The Cognito application domain prefix must be lowercase DNS-safe text."
  }
}

variable "callback_urls" {
  type = list(string)

  validation {
    condition     = length(var.callback_urls) > 0 && alltrue([for url in var.callback_urls : startswith(url, "https://")])
    error_message = "Application Cognito callback URLs must be HTTPS."
  }
}

variable "logout_urls" {
  type = list(string)

  validation {
    condition     = length(var.logout_urls) > 0 && alltrue([for url in var.logout_urls : startswith(url, "https://")])
    error_message = "Application Cognito logout URLs must be HTTPS."
  }
}

variable "ses_from_email" {
  type = string
}

variable "ses_source_arn" {
  type = string
}

variable "tags" {
  type    = map(string)
  default = {}
}

variable "managed_login_domain" {
  type    = string
  default = ""

  validation {
    condition     = var.managed_login_domain == "" || var.managed_login_domain == "app-auth-dev.recruiterreply.com"
    error_message = "The application managed-login domain is approved only for app-auth-dev.recruiterreply.com."
  }
}

variable "managed_login_certificate_arn" {
  type    = string
  default = ""

  validation {
    condition = var.managed_login_certificate_arn == "" || can(regex(
      "^arn:aws:acm:us-east-1:[0-9]{12}:certificate/[0-9a-f-]+$",
      var.managed_login_certificate_arn
    ))
    error_message = "The application managed-login certificate must be a reviewed us-east-1 ACM certificate ARN."
  }
}

resource "aws_cognito_user_pool" "application" {
  name                     = "recruiterreply-${var.environment}-application"
  deletion_protection      = "ACTIVE"
  username_attributes      = ["email"]
  auto_verified_attributes = ["email"]
  mfa_configuration        = "OFF"
  user_pool_tier           = "ESSENTIALS"

  email_configuration {
    email_sending_account = "DEVELOPER"
    from_email_address    = var.ses_from_email
    source_arn            = var.ses_source_arn
  }

  password_policy {
    minimum_length                   = 14
    require_lowercase                = true
    require_numbers                  = true
    require_symbols                  = true
    require_uppercase                = true
    temporary_password_validity_days = 2
  }

  account_recovery_setting {
    recovery_mechanism {
      name     = "verified_email"
      priority = 1
    }
  }

  tags = var.tags
}

resource "aws_cognito_user_pool_domain" "hosted" {
  domain       = var.domain_prefix
  user_pool_id = aws_cognito_user_pool.application.id
}

resource "aws_cognito_user_pool_domain" "managed_login" {
  count = var.managed_login_domain == "" ? 0 : 1

  domain                = var.managed_login_domain
  user_pool_id          = aws_cognito_user_pool.application.id
  certificate_arn       = var.managed_login_certificate_arn
  managed_login_version = 2

  lifecycle {
    precondition {
      condition     = var.managed_login_certificate_arn != ""
      error_message = "A reviewed ACM certificate is required for the application managed-login domain."
    }
  }
}

output "user_pool_id" {
  value = aws_cognito_user_pool.application.id
}

output "issuer" {
  value = "https://cognito-idp.us-east-1.amazonaws.com/${aws_cognito_user_pool.application.id}"
}

output "hosted_domain" {
  value = aws_cognito_user_pool_domain.hosted.domain
}

output "managed_login_distribution" {
  value = var.managed_login_domain == "" ? null : {
    domain_name = aws_cognito_user_pool_domain.managed_login[0].cloudfront_distribution
    zone_id     = aws_cognito_user_pool_domain.managed_login[0].cloudfront_distribution_zone_id
  }
}
