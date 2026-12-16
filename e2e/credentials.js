// Test account for the end-to-end tests.
// The password is never stored in the repo: set E2E_PASSWORD before running
// Playwright (E2E_EMAIL overrides the email). The registration spec creates
// the account on first run if it does not exist.
export const TEST_USER = {
  name:     'Test User',
  email:    process.env.E2E_EMAIL || 'primeaxissoftware@gmail.com',
  mobile:   '9994439081',
  password: process.env.E2E_PASSWORD || '',
  business: 'PrimeAxis Software Private Limited',
}

if (!TEST_USER.password) {
  throw new Error('Set E2E_PASSWORD to run the end-to-end tests.')
}
