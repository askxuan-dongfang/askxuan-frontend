import { defineConfig } from '@playwright/test'
export default defineConfig({
  testDir: 'tests',
  testMatch: 'shifang-console.spec.ts',
  workers: 1,
  timeout: 50000,
  reporter: 'list',
  use: {
    baseURL: 'http://127.0.0.1:56935',
    headless: true,
    trace: 'retain-on-failure',
    launchOptions: { args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader'] },
  },
  webServer: {
    command: 'node fixtures/shifang-console.mjs',
    url: 'http://127.0.0.1:56935/fixture',
    reuseExistingServer: false,
  },
})
