import { test, expect } from '../support/test';
import { analysis } from '../support/fixtures';

test.describe('cookie authentication and CSRF', () => {
  test('sends the session cookie and retries once after a stale CSRF token', async ({ authedPage: page }) => {
    await page.addInitScript(() => {
      window.__APP_CONFIG__ = { ...window.__APP_CONFIG__, AUTH_MODE: 'cookie' };
    });
    await page.route('**/config.js', async (route) => {
      await route.fulfill({
        contentType: 'application/javascript',
        body: 'window.__APP_CONFIG__ = { API_BASE_URL: "__RUNTIME_API_BASE_URL__", AUTH_MODE: "cookie" };',
      });
    });
    await page.context().addCookies([
      { name: 'rr_session', value: 'dev-session', url: 'http://localhost:4173', httpOnly: true },
    ]);

    const requests: Array<{ csrf: string | undefined; cookie: string | undefined }> = [];
    let csrfRequests = 0;
    await page.route('**/api/auth/csrf', async (route) => {
      csrfRequests += 1;
      await route.fulfill({
        headers: { 'Set-Cookie': `__Host-rr_csrf=${csrfRequests === 1 ? 'stale-token' : 'fresh-token-1'}; Path=/; Secure; SameSite=Strict` },
        json: { token: csrfRequests === 1 ? 'stale-token' : 'fresh-token-1' },
      });
    });
    await page.route('**/api/analyze-recruiter-message', async (route) => {
      const headers = route.request().headers();
      requests.push({ csrf: headers['x-csrf-token'], cookie: headers.cookie });
      if (requests.length === 1) {
        await route.fulfill({
          status: 400,
          headers: { 'X-RR-CSRF-REJECTED': 'true' },
          json: { error: 'csrf_token_invalid' },
        });
        return;
      }
      await route.fulfill({ json: analysis });
    });

    await page.goto('/analyze');
    await page.getByLabel('Recruiter message input').fill('Hello from the CSRF smoke test');
    await page.getByRole('button', { name: /Analyze Message/ }).click();

    await expect(page.getByRole('heading', { name: /Analysis Results/ })).toBeVisible();
    expect((await page.context().cookies()).some((cookie) => cookie.name === '__Host-rr_csrf')).toBeTruthy();
    expect(requests).toHaveLength(2);
    expect(requests[0].csrf).toBe('stale-token');
    expect(requests[1].csrf).toBe('fresh-token-1');
    expect(requests[0].cookie).toContain('rr_session=dev-session');
    expect(requests[0].cookie).toContain('__Host-rr_csrf=stale-token');
  });

  test('does not retry an ordinary validation 400', async ({ authedPage: page }) => {
    let attempts = 0;
    await page.route('**/api/analyze-recruiter-message', async (route) => {
      attempts += 1;
      await route.fulfill({ status: 400, json: { error: 'Recruiter message cannot be empty' } });
    });

    await page.goto('/analyze');
    await page.getByLabel('Recruiter message input').fill('Hello');
    await page.getByRole('button', { name: /Analyze Message/ }).click();

    await expect(page.getByRole('alert')).toContainText('Recruiter message cannot be empty');
    expect(attempts).toBe(1);
  });
});
