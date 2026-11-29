# Authenticated Dev/Test Playwright validation

The repository has two Playwright entry points:

- `npm run test:e2e` runs the local frontend regression suite with mocked API responses.
- `npx playwright test --config=playwright.auth.config.ts` runs a real browser session against a deployed Dev or Test site.

## Local authenticated run

Use dedicated lower-environment accounts. Do not use a personal account or save credentials in the repository. Authenticated validation has two deliberate phases:

1. The Dev/Test perimeter redirects to its native Cognito username/password UI. This account is an environment gate and must not use Google.
2. After the perimeter session is established, the browser opens RecruiterReply's application login and selects `Continue with email`. The application account is then authenticated separately. The application UI may also offer `Continue with Google` for real users.

```bash
export PLAYWRIGHT_ENV=dev
export BASE_URL=https://dev.recruiterreply.com
export PLAYWRIGHT_USERNAME='lower-environment-test-user@example.com'
export PLAYWRIGHT_PASSWORD='use-a-local-secret-store'
# Required: the application account is intentionally separate from the perimeter user.
export PLAYWRIGHT_APP_USERNAME='lower-environment-app-user@example.com'
export PLAYWRIGHT_APP_PASSWORD='use-a-local-secret-store'
npx playwright install chromium
npx playwright test --config=playwright.auth.config.ts
```

The automated path uses a dedicated CI account and `PLAYWRIGHT_TOTP_SECRET`.
Playwright generates the six-digit code in memory at runtime. Do not place an
OTP or TOTP seed in source, a committed `.env` file, a test fixture, a URL, or
a persistent artifact. The default storage state is written under the
operating system temporary directory. Override `PLAYWRIGHT_AUTH_DIR` only with
a local ignored directory.

The authenticated setup stores only the browser state needed by the dependent tests. Delete the temporary directory after use and never upload it. Playwright reports may contain screenshots and traces, but must not contain credentials, tokens, authorization codes, or storage state.

## GitHub Actions

`.github/workflows/playwright-authenticated.yml` runs automatically after the
promotion workflow explicitly dispatches it for a successful Dev/Test
deployment, and can also be dispatched manually. Configure these secrets
separately in the GitHub `dev` and `test` Environments:

- `PLAYWRIGHT_USERNAME`
- `PLAYWRIGHT_PASSWORD`
- `PLAYWRIGHT_TOTP_SECRET`
- `PLAYWRIGHT_APP_USERNAME` and `PLAYWRIGHT_APP_PASSWORD` for the separate application Cognito account
- `PLAYWRIGHT_APP_TOTP_SECRET` when the application account differs and requires MFA

Before an environment job or credential-bearing step can start, a separate
secretless preflight checks out the immutable workflow-dispatch commit from
`main`. It requires the selected test revision to equal the deployed SHA and
independently be an ancestor of that trusted snapshot; SHA equality alone is
not a trust decision. The selected test revision remains release-evidence
metadata only. The executable lockfile, Playwright configuration, setup, and
tests are pinned to a separately recorded `acceptanceRevision` equal to the
trusted workflow snapshot, so a caller cannot select an older merged harness
that predates current credential-destination protections. The preflight also binds the
release manifest to a successful `build.yml` run on `main`, the same repository
ID, deployed SHA, backend digest, environment, artifact ID, and run URL. The
credentialed job then checks out only `acceptanceRevision`, the trusted main
snapshot, and rechecks the manifest hash before dependency installation. Repository lifecycle scripts are
disabled during `npm ci`; Dev/Test secrets are scoped only to the final browser
validation step. Fork commits, unmerged PR commits, ref drift, expired or
mismatched artifacts, and non-build workflow artifacts fail closed without
materializing browser credentials.

If promotion dispatches acceptance before the artifact-owning build run reaches a
terminal state, the secretless preflight polls that exact immutable run attempt
for a bounded five-minute retry window. It proceeds only after `completed/success`; failure, cancellation,
timeout, provenance drift, or an unsupported state remains blocked before the
environment job and browser credentials are materialized.

GitHub Environment deployment-branch protection must also restrict both `dev`
and `test` to the default branch because repository workflow code cannot revoke
historical branch copies of an older credentialed workflow. Under separate
action-time owner approval, both environments were restricted to the branch
named `main`; Test retained its separate required-reviewer rule. Verify those
live policies remain in force before credentialed acceptance.

The existing `PLAYWRIGHT_USERNAME` and `PLAYWRIGHT_PASSWORD` secrets are used only for the perimeter gate. The `PLAYWRIGHT_APP_*` secrets are required for the separate application login. Google is never used by the perimeter setup.

This means a successful perimeter redirect alone is not an authenticated application test: the setup must complete the second application sign-in before the tools, refresh, deep-link, logout, and session-safety assertions run.

Use dedicated invited accounts with the minimum lower-environment access. Enroll
the TOTP seeds once with Cognito's `AssociateSoftwareToken` and
`VerifySoftwareToken` APIs, then store them only as GitHub Environment
secrets. They must never be placed in Terraform state, logs, or artifacts. A
static MFA code is not acceptable. If the environment still requires
interactive email verification, the job must fail with a clear prerequisite
message rather than weakening MFA or guessing a code.

The workflow does not upload the temporary authentication directory. It retains only the HTML report, screenshots, and traces needed to diagnose a failed run.

Deployment-status runs are intentionally limited to successful `dev` and `test` deployment records; unrelated environments and failed deployments are ignored.

The post-deployment job is evidence collection and does not promote, merge, or change environment configuration.

## Codex interactive browser validation

For Codex-driven interactive validation, enable the `js_repl` feature in the Codex configuration and start a new Codex session. Use a persistent, isolated Playwright browser context for the selected environment, and keep credentials and storage state outside the repository. The interactive session and the GitHub Actions workflow are separate validation paths: interactive Codex work is useful for investigation and guided acceptance, while CI provides repeatable post-deployment evidence.

Never paste credentials into chat, commit browser state, or reuse a Production account. Dev and Test remain the only environments covered by this workflow; Production requires a separate owner command.
