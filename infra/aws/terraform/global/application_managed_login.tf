data "aws_route53_zone" "application_managed_login" {
  count = length(var.private_environment_application_managed_login_domains) == 0 ? 0 : 1

  name         = "recruiterreply.com."
  private_zone = false
}

resource "aws_route53_record" "application_managed_login" {
  for_each = {
    for env, identity in module.application_identity : env => identity
    if identity.managed_login_distribution != null
  }

  zone_id = data.aws_route53_zone.application_managed_login[0].zone_id
  name    = var.private_environment_application_managed_login_domains[each.key]
  type    = "A"

  alias {
    name                   = each.value.managed_login_distribution.domain_name
    zone_id                = each.value.managed_login_distribution.zone_id
    evaluate_target_health = false
  }
}

check "application_managed_login_prerequisites" {
  assert {
    condition = (
      toset(keys(var.private_environment_application_managed_login_domains)) ==
      toset(keys(var.private_environment_application_managed_login_certificate_arns)) &&
      toset(keys(var.private_environment_application_managed_login_domains)) ==
      var.cognito_bff_managed_login_branding_environments &&
      alltrue([
        for env in keys(var.private_environment_application_managed_login_domains) :
        var.enable_application_identity &&
        contains(var.application_identity_environments, env) &&
        contains(var.cognito_bff_managed_login_branding_environments, env)
      ])
    )
    error_message = "Managed application login requires matching domain/certificate keys plus enabled application identity and BFF branding for the same Dev environment."
  }
}
