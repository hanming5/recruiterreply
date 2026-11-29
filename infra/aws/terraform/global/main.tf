data "aws_caller_identity" "current" {}

resource "aws_budgets_budget" "cloudwatch_observability" {
  name         = "${var.app_name}-cloudwatch-observability"
  budget_type  = "COST"
  limit_amount = "10"
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  cost_filter {
    name   = "Service"
    values = ["AmazonCloudWatch"]
  }

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 100
    threshold_type             = "PERCENTAGE"
    notification_type          = "ACTUAL"
    subscriber_email_addresses = [var.cloudwatch_budget_notification_email]
  }

  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 100
    threshold_type             = "PERCENTAGE"
    notification_type          = "FORECASTED"
    subscriber_email_addresses = [var.cloudwatch_budget_notification_email]
  }
}

module "bff_sessions" {
  count = var.create_bff_session_infrastructure ? 1 : 0

  source = "../modules/bff_sessions"

  app_name     = var.app_name
  environments = var.bff_session_environments
  tags         = var.tags
}

module "application_identity" {
  for_each = var.enable_application_identity ? var.application_identity_environments : toset([])

  source        = "../modules/application_identity"
  environment   = each.key
  domain_prefix = var.application_identity_cognito_domain_prefixes[each.key]
  callback_urls = var.application_identity_callback_urls[each.key]
  logout_urls   = var.application_identity_logout_urls[each.key]
  managed_login_domain = lookup(
    var.private_environment_application_managed_login_domains, each.key, ""
  )
  managed_login_certificate_arn = lookup(
    var.private_environment_application_managed_login_certificate_arns, each.key, ""
  )
  ses_from_email = var.private_environment_ses_from_email
  ses_source_arn = var.private_environment_ses_source_arn
  tags           = var.tags
}

module "cognito_bff" {
  for_each = var.enable_cognito_bff ? var.cognito_bff_environments : toset([])

  source = "../modules/cognito_bff"

  environment = each.key
  user_pool_id = coalesce(
    try(module.application_identity[each.key].user_pool_id, null),
    lookup(var.cognito_bff_user_pool_ids, each.key, "")
  )
  resource_identifier = var.cognito_bff_resource_identifiers[each.key]
  callback_urls       = var.cognito_bff_callback_urls[each.key]
  logout_urls         = var.cognito_bff_logout_urls[each.key]
  # Application BFF only: the private environment edge identity module stays
  # native-Cognito-only, while the app can offer native email/password and Google.
  supported_identity_providers = lookup(
    var.cognito_bff_supported_identity_providers,
    each.key,
    var.enable_application_identity && contains(var.application_identity_environments, each.key)
    ? ["COGNITO"]
    : ["COGNITO", "Google"]
  )
  enable_managed_login_branding = contains(var.cognito_bff_managed_login_branding_environments, each.key)
  tags                          = var.tags

  # Branding must not be created before the v2 custom domain and its DNS alias.
  depends_on = [aws_route53_record.application_managed_login]
}

# Account-wide GitHub Actions OIDC trust + deploy role, shared by deploy-dev.yml,
# deploy-test.yml, and deploy-prod.yml. Not environment-scoped, so it lives here
# rather than in envs/*.
module "github_oidc" {
  source = "../modules/github_oidc"

  name_prefix           = var.app_name
  github_repo           = var.github_repo
  aws_account_id        = data.aws_caller_identity.current.account_id
  aws_region            = var.aws_region
  github_environments   = ["dev", "test", "prod"]
  frontend_bucket_names = var.frontend_bucket_names
  cloudfront_distribution_ids = {
    dev  = "E2JWU1TLDA6YRS"
    test = "E2IGR9MYMWVQFI"
    prod = "EHWW9BKSSF64L"
  }
  ec2_instance_id = var.github_actions_ec2_instance_id
}

# Frontend S3 buckets + CloudFront distributions for all three environments.
# This module already fans out per environment internally (for_each over
# frontend_bucket_names), so it stays a single global apply rather than being
# split into envs/dev, envs/test, envs/prod.
module "frontend" {
  source = "../modules/frontend"

  create_buckets        = var.create_frontend_buckets
  frontend_bucket_names = var.frontend_bucket_names
  aws_account_id        = data.aws_caller_identity.current.account_id
  # Existing CloudFront IDs verified against the reviewed #345 Terraform plan.
  # These values must be reconciled if a distribution is ever replaced.
  existing_cloudfront_distribution_ids = {
    dev  = "E2JWU1TLDA6YRS"
    test = "E2IGR9MYMWVQFI"
    prod = "EHWW9BKSSF64L"
  }
  enable_private_dev_distribution  = var.enable_private_dev_distribution
  enable_private_test_distribution = var.enable_private_test_distribution
  enable_private_test_api_routing  = var.enable_private_test_api_routing
  enable_private_dev_api_routing   = var.enable_private_dev_api_routing
  enable_private_edge_associations = (
    var.enable_private_edge_associations &&
    var.enable_private_edge_functions &&
    var.enable_private_edge_runtime_state &&
    var.enable_private_environment_identity
  )
  private_edge_association_environments = var.private_edge_environments
  private_edge_function_arns = {
    for env, function in module.private_edge_function : env => function.qualified_arn
  }
}

resource "aws_s3_bucket" "postgres_backups" {
  bucket        = "${var.app_name}-postgres-backups-${data.aws_caller_identity.current.account_id}"
  force_destroy = false

  lifecycle {
    prevent_destroy = true
  }

  tags = {
    Name        = "${var.app_name}-postgres-backups"
    Application = var.app_name
    Purpose     = "PostgreSQL backups"
  }
}

resource "aws_s3_bucket_ownership_controls" "postgres_backups" {
  bucket = aws_s3_bucket.postgres_backups.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_public_access_block" "postgres_backups" {
  bucket                  = aws_s3_bucket.postgres_backups.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "postgres_backups" {
  bucket = aws_s3_bucket.postgres_backups.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "postgres_backups" {
  bucket = aws_s3_bucket.postgres_backups.id

  rule {
    id     = "expire-postgres-backups-after-30-days"
    status = "Enabled"

    filter {}

    expiration {
      days = 30
    }
  }
}

data "aws_iam_policy_document" "postgres_backups" {
  statement {
    sid     = "DenyInsecureTransport"
    effect  = "Deny"
    actions = ["s3:*"]
    resources = [
      aws_s3_bucket.postgres_backups.arn,
      "${aws_s3_bucket.postgres_backups.arn}/*",
    ]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }

  statement {
    sid     = "RequireServerSideEncryption"
    effect  = "Deny"
    actions = ["s3:PutObject"]
    resources = [
      "${aws_s3_bucket.postgres_backups.arn}/*",
    ]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "StringNotEquals"
      variable = "s3:x-amz-server-side-encryption"
      values   = ["AES256"]
    }
  }
}

resource "aws_s3_bucket_policy" "postgres_backups" {
  bucket = aws_s3_bucket.postgres_backups.id
  policy = data.aws_iam_policy_document.postgres_backups.json
}
