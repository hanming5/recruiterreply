# Issue #760 — Dev Cognito identity boundary

Dev uses two independent Cognito authorities:

- `recruiterreply-dev-testers` remains the invite-only CloudFront perimeter
  pool and continues to back the Dev edge session.
- `recruiterreply-dev-application` is the application-owned pool. Its hosted
  domain, BFF client, API resource server, and machine clients are separate
  from the perimeter pool.

The global Terraform root provisions the application pool only when
`enable_application_identity` is explicitly enabled. The application BFF
module then targets that pool, while the perimeter identity module remains
unchanged. The application pool starts with native Cognito email
authentication; adding Google to it requires a separate reviewed provider
configuration because provider credentials must remain out of Terraform
source and state inputs.

## Rollback

Disable the application identity feature in the reviewed Dev Terraform inputs,
restore the previous `CognitoBff:*` values in
`recruiterreply/dev/backend-app-secrets`, and redeploy the backend. Do not
delete either pool or its users during rollback. The old application identity
records remain preserved for a separately approved migration or linking flow.

After changing the application BFF client, update only the application secret
fields (`CognitoBff:Issuer`, `Domain`, `ClientId`, `ClientSecret`, and the
machine-client values). Do not update `DEV_COGNITO_DOMAIN` or
`DEV_COGNITO_CLIENT_ID`; those continue to identify the perimeter client.

The application secret must also retain the existing API audience, callback and
logout URIs, session table/KMS identifiers, and CSRF settings. Read back only
non-secret metadata and secret key names during verification; never print client
secrets, OAuth codes, tokens, cookies, or passwords.

After the backend restarts with the rotated secret, the Dev acceptance check
must authenticate once through the perimeter account and once through a
different application-pool account, then verify that application logout leaves
the perimeter session intact.
