import { defineConfig } from '@playwright/test';

const baseURL = 'http://127.0.0.1:4397/lab/markdown/';
export default defineConfig({
  testDir: './e2e',
  workers: 1,
  timeout: 90_000,
  expect: { timeout: 30_000 },
  use: { baseURL, trace: 'retain-on-failure' },
  webServer: {
    command: 'npm run preview -- --host 127.0.0.1 --port 4397 --strictPort --base /lab/markdown/',
    url: baseURL,
    reuseExistingServer: false,
  },
});
