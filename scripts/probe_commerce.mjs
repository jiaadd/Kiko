// Unauthorized and malformed-input boundaries only. No accounts, orders or money are created.
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { writeFileSync } from 'node:fs';

const configuration = fileURLToPath(new URL('../Kiko/Resources/AppConfiguration.plist', import.meta.url));
const read = name => execFileSync('/usr/bin/plutil', ['-extract', name, 'raw', '-o', '-', configuration], { encoding: 'utf8' }).trim();
const base = read('SUPABASE_URL');
const key = read('SUPABASE_PUBLIC_KEY');
if (base !== 'https://dmbxaalmrqnypjprlwbx.supabase.co') throw new Error('Unexpected project');
const endpoint = '/functions/v1/commerce';
const notifications = '/functions/v1/commerce-notifications';
const id = '01234567-89ab-4def-8123-456789abcdef';
const results = [];

async function probe(name, path, body, statuses, code, headers = {}, method = 'POST') {
  const response = await fetch(base + path, {
    method, headers: { apikey: key, 'content-type': 'application/json', ...headers },
    ...(method === 'GET' ? {} : { body: JSON.stringify(body) }), signal: AbortSignal.timeout(20000)
  });
  const data = await response.json();
  const result = { name, status: response.status, code: data.code ?? null,
    passed: statuses.includes(response.status) && (!code || data.code === code) };
  results.push(result);
  if (!result.passed) throw new Error('Commerce boundary failed: ' + JSON.stringify(result));
}

await probe('wrong_method', endpoint, null, [405], 'method_not_allowed', {}, 'GET');
await probe('missing_api_key', endpoint, { action: 'snapshot' }, [401], 'invalid_api_key', { apikey: '' });
await probe('missing_user_session', endpoint, { action: 'snapshot' }, [401], 'invalid_session');
await probe('malformed_user_session', endpoint, { action: 'snapshot' }, [401], 'invalid_session', { authorization: 'Bearer invalid' });
await probe('client_diamond_amount_rejected', endpoint, { action: 'begin_order', request_id: id, product_id: 'pbpzlrnnkragkmfg', diamonds: 18000 }, [400], 'invalid_request');
await probe('client_verified_payload_rejected', endpoint, { action: 'verify_transaction', transaction_id: '1', _verified: true, owner_id: id }, [400], 'invalid_request');
await probe('malformed_history_cursor', endpoint, { action: 'history', cursor: { timestamp: 'invalid', event_key: 'untrusted' } }, [400], 'invalid_request');
await probe('anonymous_commerce_rpc_denied', '/rest/v1/rpc/commerce_action', {
  p_user_id: id, p_session_id: id, p_action: 'snapshot', p_payload: {}
}, [401, 403], null);
await probe('anonymous_settlement_rpc_denied', '/rest/v1/rpc/commerce_settle', {
  p_user_id: id, p_session_id: id, p_tx: {}, p_notification: null
}, [401, 403], null);
await probe('notification_missing_signed_payload', notifications, {}, [400], 'invalid_request');
await probe('notification_injected_fields_rejected', notifications, { signedPayload: 'invalid', diamonds: 100, verified: true }, [400], 'invalid_request');
await probe('notification_unsigned_payload_never_accepted', notifications, { signedPayload: 'invalid' }, [400, 401, 503], null);

const report = { project_ref: 'dmbxaalmrqnypjprlwbx', checked_at: new Date().toISOString(),
  scope: 'unauthorized and malformed input only; no users, orders, purchases, checkins or wallet credits; missing Apple configuration may return 503 for unsigned notifications', results };
writeFileSync(new URL('../docs/commerce-boundary-probes.json', import.meta.url), JSON.stringify(report, null, 2) + '\n');
console.log(JSON.stringify(report, null, 2));
