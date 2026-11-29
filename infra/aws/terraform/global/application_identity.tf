check "application_identity_prerequisites" {
  assert {
    condition = !var.enable_application_identity || (
      length(trimspace(var.private_environment_ses_from_email)) > 0 &&
      length(trimspace(var.private_environment_ses_source_arn)) > 0 &&
      alltrue([
        for env in var.application_identity_environments :
        length(trimspace(lookup(var.application_identity_cognito_domain_prefixes, env, ""))) > 0 &&
        length(lookup(var.application_identity_callback_urls, env, [])) > 0 &&
        length(lookup(var.application_identity_logout_urls, env, [])) > 0
      ]) &&
      length(distinct([
        for env in var.application_identity_environments :
        lookup(var.application_identity_cognito_domain_prefixes, env, "")
      ])) == length(var.application_identity_environments) &&
      length(setintersection(
        toset([
          for env in var.application_identity_environments :
          lookup(var.application_identity_cognito_domain_prefixes, env, "")
        ]),
        toset(values(var.private_environment_cognito_domain_prefixes))
      )) == 0
    )
    error_message = "Application Cognito identity requires SES settings, callback/logout URLs, and domain prefixes distinct from perimeter Cognito domains."
  }
}
