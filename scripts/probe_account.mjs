// Non-mutating deployment boundary probes only. Never creates users or sends email.
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { writeFileSync } from 'node:fs';
const config = fileURLToPath(new URL('../Kiko/Resources/AppConfiguration.plist', import.meta.url));
const read = key => execFileSync('/usr/bin/plutil', ['-extract', key, 'raw', '-o', '-', config], { encoding: 'utf8' }).trim();
const base = read('SUPABASE_URL');
const key = read('SUPABASE_PUBLIC_KEY');
const results = [];
async function probe(name, path, body, expectedStatus, expectedCode, includeKey = true) {
  const response = await fetch(base + path, {
    method: 'POST', headers: { 'Content-Type': 'application/json', ...(includeKey ? { apikey: key } : {}) },
    body: JSON.stringify(body), signal: AbortSignal.timeout(15000)
  });
  const data = await response.json();
  const statusMatches = Array.isArray(expectedStatus) ? expectedStatus.includes(response.status) : response.status === expectedStatus;
  const result = { name, status: response.status, code: data.code ?? null, passed: statusMatches && (!expectedCode || data.code === expectedCode) };
  results.push(result);
  if (!result.passed) throw new Error('Boundary probe failed: ' + JSON.stringify(result));
}
await probe('missing_api_key', '/functions/v1/account', {}, 401, 'invalid_api_key', false);
await probe('invalid_action', '/functions/v1/account', { action: 'invalid' }, 400, 'invalid_action');
await probe('missing_login_fields', '/functions/v1/account', { action: 'login' }, 400, 'invalid_input');
await probe('anonymous_lookup_denied', '/rest/v1/rpc/account_email_exists', { p_email: 'probe-invalid' }, [401, 403], null);
await probe('anonymous_limiter_denied', '/rest/v1/rpc/account_rate_limit', { p_action: 'login', p_email_hash: 'invalid' }, [401, 403], null);
// Optional deployment diagnostic for the Auth + service RPC boundary after a key-format change.
// A reserved .invalid domain is used; only a rate-limit hash is written, never an Auth account.
if (process.argv.includes('--include-auth-boundary')) {
  const response = await fetch(base + '/functions/v1/account', {
    method: 'POST', headers: { 'Content-Type': 'application/json', apikey: key },
    body: JSON.stringify({ action: 'login', email: `kiko-probe-${crypto.randomUUID()}@example.invalid`, password: 'Boundary-check-no-account' }),
    signal: AbortSignal.timeout(30000)
  });
  const data = await response.json();
  const result = { name: 'unknown_reserved_email_challenge', status: response.status,
    code: data.code ?? null, passed: response.status === 200 && data.next_step === 'register' && typeof data.registration_token === 'string' && data.registration_token.length > 0 };
  results.push(result);
  if (!result.passed) throw new Error('Auth boundary probe failed: ' + JSON.stringify(result));
}
const report = { project_ref: 'dmbxaalmrqnypjprlwbx', checked_at: new Date().toISOString(), scope: process.argv.includes('--include-auth-boundary')
  ? 'invalid inputs, unauthorized RPC, reserved nonexistent email -> registration challenge; no account/session created or email sent; one rate hash may be written'
  : 'invalid input and unauthorized RPC only; no signup/login/email performed', results };
writeFileSync(new URL('../docs/account-boundary-probes.json', import.meta.url), JSON.stringify(report, null, 2) + '\n');
console.log(JSON.stringify(report, null, 2));
