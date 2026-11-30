import { test, expect } from '@playwright/test';

const baseUrl = process.env.DEV_SMOKE_BASE_URL;
const email = process.env.DEV_SMOKE_EMAIL;
const password = process.env.DEV_SMOKE_PASSWORD;
const oidcToken = process.env.DEV_SMOKE_OIDC_TOKEN;

test.describe('deployed Dev authenticated smoke', () => {
  test.skip(!baseUrl || !email || !password || !oidcToken, 'Dev smoke credentials are not configured');

  test('authenticates with cookies and exercises the deployed API', async ({ page }) => {
    const origin = new URL(baseUrl!).origin;
    await page.route('**/*', async (route) => {
      const requestUrl = new URL(route.request().url());
      if (requestUrl.origin !== origin) {
        await route.continue();
        return;
      }
      await route.continue({ headers: { ...route.request().headers(), 'x-rr-ci-oidc-token': oidcToken! } });
    });

    await page.goto('/login');
    await page.getByRole('button', { name: 'Continue with email' }).click();
    await page.getByLabel(/username|email/i).fill(email!);
    await page.getByLabel(/password/i).fill(password!);
    await page.getByRole('button', { name: /sign in|login/i }).click();

    await expect(page).toHaveURL(/dashboard|home/);
    // The OIDC header is only an edge bootstrap credential. Remove it after
    // Cognito completes so the remaining checks prove the BFF cookie works.
    await page.unroute('**/*');
    await page.goto('/dashboard');
    const me = await page.request.get(`${origin}/api/auth/me`);
    expect(me.ok()).toBeTruthy();
    expect(await page.evaluate(() => document.cookie.includes('__Host-rr_csrf='))).toBeTruthy();

    await page.goto('/analyze');
    await page.getByLabel('Recruiter message input').fill('Dev smoke recruiter message');
    await page.getByRole('button', { name: /Analyze Message/ }).click();
    await expect(page.getByRole('heading', { name: /Analysis Results/ })).toBeVisible();

    await page.goto('/reply');
    await page.getByLabel('Recruiter message', { exact: true }).fill('Dev smoke recruiter message');
    await page.getByRole('button', { name: /Generate Reply/ }).click();
    await expect(page.getByRole('heading', { name: /Generated Reply/ })).toBeVisible();

    await page.goto('/compare');
    await page.getByPlaceholder('Company name').nth(0).fill('Smoke One');
    await page.getByPlaceholder('150000').nth(0).fill('160000');
    await page.getByPlaceholder('Company name').nth(1).fill('Smoke Two');
    await page.getByPlaceholder('150000').nth(1).fill('150000');
    await page.getByRole('button', { name: 'Compare Offers' }).click();
    await expect(page.getByRole('heading', { name: /Comparison Results/ })).toBeVisible();
  });
});
