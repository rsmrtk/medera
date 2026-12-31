// Medera UI test in real Chromium: login, registration of a synthetic patient, search.
// The password comes from env (scripts/test-ui.sh reads it from a Secret) and is never printed.
import { chromium } from 'playwright';
import { writeFileSync } from 'node:fs';

const base = `${process.env.APP_URL}/openmrs/spa`; // for example https://medera.stage.rsmrtk-camp.online
const out = process.env.OUT || '.';
const family = `Uitest${Date.now()}`;
// Chromium on macOS verifies TLS through Keychain, so it trusts the local root CA
const browser = await chromium.launch(process.env.PW_EXECUTABLE ? { executablePath: process.env.PW_EXECUTABLE } : {});
const page = await browser.newPage({ ignoreHTTPSErrors: false });
const dump = async (name) => writeFileSync(`${out}/${name}.yaml`, await page.locator('body').ariaSnapshot());
try {
  await page.goto(`${base}/login`);
  await page.getByLabel(/username/i).fill('admin');
  await page.getByRole('button', { name: /continue/i }).click();
  await page.locator('input[type=password]').fill(process.env.OMRS_ADMIN_PASSWORD);
  await page.getByRole('button', { name: /log in/i }).click();
  // Select the login location
  await page.waitForURL(/location|home/, { timeout: 60000 });
  if (page.url().includes('location')) {
    await page.getByRole('radio').first().check({ force: true });
    await page.getByRole('button', { name: /confirm/i }).click();
  }
  await page.waitForURL(/home/, { timeout: 60000 });
  console.log('UI login: OK');
  await page.screenshot({ path: `${out}/01-home.png` });

  await page.goto(`${base}/patient-registration`);
  await page.getByLabel(/first name/i).fill('Synthetic');
  await page.getByLabel(/family name/i).fill(family);
  await page.getByText(/^female$/i).click();
  await page.getByRole('spinbutton', { name: /day, date of birth/i }).pressSequentially('01');
  await page.getByRole('spinbutton', { name: /month, date of birth/i }).pressSequentially('01');
  await page.getByRole('spinbutton', { name: /year, date of birth/i }).pressSequentially('1990');
  await page.screenshot({ path: `${out}/02-registration.png`, fullPage: true });
  await page.getByRole('button', { name: /register patient/i }).click();
  // After registration the patient chart opens
  await page.waitForURL(/\/patient\/[0-9a-f-]{36}\/chart/, { timeout: 60000 });
  console.log(`UI registration: OK, Synthetic ${family}`);
  await page.screenshot({ path: `${out}/03-chart.png` });

  await page.getByRole('button', { name: /search patient/i }).click();
  await page.getByRole('searchbox').first().fill(family);
  await page.keyboard.press('Enter');
  const hit = page.getByText(new RegExp(`Synthetic ${family}`)).first();
  await hit.waitFor({ timeout: 30000 });
  console.log(`UI search by family name ${family}: found`);
  await page.screenshot({ path: `${out}/04-search.png` });
} catch (e) {
  await dump('error').catch(() => {});
  await page.screenshot({ path: `${out}/error.png`, fullPage: true }).catch(() => {});
  console.error('FAIL:', e.message.split('\n')[0]);
  process.exitCode = 1;
} finally {
  await browser.close();
}
