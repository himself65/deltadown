import { readFile } from 'node:fs/promises';
import { expect, test } from '@playwright/test';
import type { Result } from '../src/engine/types.ts';

test('loads the production worker from a nested URL and replays the measured stream', async ({
  page,
}) => {
  const requests: string[] = [];
  page.on('request', (r) => requests.push(r.url()));
  await page.goto('./');
  await expect(page.getByText('All 95 outputs match')).toBeVisible();
  expect(requests.every((url) => url.startsWith(page.url()))).toBeTruthy();
  const slider = page.getByRole('slider');
  await slider.focus();
  await page.keyboard.press('Home');
  await expect(slider).toHaveValue('1');
  await expect(page.locator('mark')).toContainText('The observers');
  await page.getByRole('button', { name: 'Play replay' }).click();
  await expect(slider).not.toHaveValue('1');
  await page.getByRole('button', { name: 'Pause replay' }).click();
  await page.getByRole('button', { name: 'Select a chunk on the time chart' }).click();
  // Clicking the middle of a 95-step chart straddles two chunks at device-pixel precision.
  await expect(slider).toHaveValue(/^4[78]$/);
  await page.getByLabel('Sample').selectOption('rich-long');
  await page.getByLabel('Chunk size').selectOption('0');
  const html = page.getByRole('button', { name: 'HTML', exact: true });
  await html.click();
  await expect(page.getByText('All 64 outputs match')).toBeVisible();
  await expect(html).toBeFocused();
  const pending = page.waitForEvent('download');
  await page.getByRole('button', { name: 'Export JSON' }).click();
  const data = JSON.parse(await readFile(await (await pending).path(), 'utf-8')) as Result & {
    mode: string;
  };
  expect(data.mode).toBe('html');
  expect(data.stats.writes).toBe(64);
  expect(data.stats.lexCalls).toBe(0);
  expect(data.stats.inlineCalls).toBe(0);
  expect(data.units).toEqual(Array(64).fill(0));
  expect(data.stock).toHaveLength(64);
  expect(data.incremental).toHaveLength(64);
  expect(data.mismatch).toBeNull();
  expect(data).not.toHaveProperty('chunks');
});

test('supports stopping, retrying unchanged text, and inspecting a local input as plain text', async ({
  page,
}) => {
  await page.goto('./');
  await page.getByLabel('Chunk size').selectOption('64');
  await page.getByLabel('Sample').selectOption('table-500');
  await page.getByRole('button', { name: 'Stop' }).click();
  await expect(page.getByText('Benchmark stopped.')).toBeVisible();
  const edit = page.getByRole('button', { name: 'Edit Markdown' });
  await edit.click();
  const dialog = page.getByRole('dialog');
  await dialog.getByRole('button', { name: 'Run benchmark' }).click();
  await expect(page.getByText('All 454 outputs match')).toBeVisible();
  await edit.click();
  const text = page.getByLabel('Markdown input');
  await text.fill('');
  await expect(dialog.getByRole('button', { name: 'Run benchmark' })).toBeDisabled();
  await text.fill('<img src="/never.png">\n\n**Hello**');
  await dialog.getByRole('button', { name: 'Run benchmark' }).click();
  await expect(page.locator('mark')).toContainText('<img src=');
  await expect(page.locator('img[src="/never.png"]')).toHaveCount(0);
  await page.getByRole('button', { name: 'Run benchmark' }).click();
  await expect(page.locator('mark')).toContainText('Hello');
});

test('keeps controls, replay and documentation usable on mobile', async ({ page }) => {
  await page.setViewportSize({ width: 375, height: 812 });
  await page.goto('./');
  await expect(page.getByText('All 95 outputs match')).toBeVisible();
  await page.getByRole('button', { name: 'Switch to light theme' }).click();
  await expect(page.getByRole('button', { name: 'Switch to dark theme' })).toBeVisible();
  for (const name of ['Methodology', 'API guide']) {
    await page.getByRole('button', { name }).click();
    await expect(page.getByRole('dialog', { name })).toBeVisible();
    await page.keyboard.press('Escape');
    await expect(page.getByRole('dialog')).toHaveCount(0);
  }
  for (const width of [320, 390, 640, 768, 1024]) {
    await page.setViewportSize({ width, height: 820 });
    expect(await page.evaluate(() => document.documentElement.scrollWidth)).toBe(width);
  }
  await page.locator('.trace').scrollIntoViewIfNeeded();
  await expect(page.locator('mark')).toBeInViewport();
});

test('copies the one-sentence prompt and offers a fallback when clipboard access fails', async ({
  page,
  context,
}) => {
  await context.grantPermissions(['clipboard-read', 'clipboard-write']);
  await page.goto('./');
  await page.getByRole('button', { name: 'Copy install prompt' }).click();
  await expect(page.getByText('Prompt copied')).toBeVisible();
  const text = await page.evaluate(() => navigator.clipboard.readText());
  expect(text).toContain('https://github.com/himself65/deltadown');
  await page.evaluate(() => Object.defineProperty(navigator, 'clipboard', { value: undefined }));
  await page.getByRole('button', { name: /Prompt copied|Copy install prompt/ }).click();
  await expect(page.getByRole('textbox', { name: 'Install prompt' })).toHaveValue(text);
});
