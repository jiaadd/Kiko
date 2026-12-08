// Non-mutating deployment boundaries. No users, uploads, check-ins, money or messages.
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { writeFileSync } from 'node:fs';
const config = fileURLToPath(new URL('../Kiko/Resources/AppConfiguration.plist', import.meta.url));
const read = name => execFileSync('/usr/bin/plutil', ['-extract', name, 'raw', '-o', '-', config], { encoding: 'utf8' }).trim();
const base = read('SUPABASE_URL');
const key = read('SUPABASE_PUBLIC_KEY');
const results = [];
async function probe(name, path, body, statuses, code, headers = {}) {
  const response = await fetch(base + path, {
    method: 'POST', headers: { apikey: key, 'content-type': 'application/json', ...headers },
    body: JSON.stringify(body), signal: AbortSignal.timeout(20000)
  });
  const data = await response.json();
  const result = { name, status: response.status, code: data.code ?? null,
    passed: statuses.includes(response.status) && (!code || data.code === code) };
  results.push(result);
  if (!result.passed) throw new Error('Community boundary failed: ' + JSON.stringify(result));
}
const endpoint = '/functions/v1/community';
await probe('missing_api_key', endpoint, { action: 'feed' }, [401], 'invalid_api_key', { apikey: '' });
await probe('missing_user_session', endpoint, { action: 'feed' }, [401], 'invalid_session');
await probe('malformed_user_session', endpoint, { action: 'feed' }, [401], 'invalid_session', { authorization: 'Bearer invalid' });
await probe('client_actor_spoof_rejected', endpoint, { action: 'feed', user_id: '01234567-89ab-4def-8123-456789abcdef' }, [400], 'invalid_input');
await probe('client_moderation_denied', endpoint, { action: 'moderate', id: '01234567-89ab-4def-8123-456789abcdef', decision: 'approve' }, [403], 'forbidden');
await probe('anonymous_community_rpc_denied', '/rest/v1/rpc/community_action', {
  p_user_id: '01234567-89ab-4def-8123-456789abcdef', p_session_id: '11234567-89ab-4def-8123-456789abcdef', p_action: 'wallet', p_payload: {}
}, [401, 403], null);
await probe('anonymous_moderation_rpc_denied', '/rest/v1/rpc/community_moderate', {
  p_id: '01234567-89ab-4def-8123-456789abcdef', p_decision: 'approve', p_reason: null
}, [401, 403], null);
const report = { project_ref: 'dmbxaalmrqnypjprlwbx', checked_at: new Date().toISOString(),
  scope: 'invalid input and unauthorized boundaries only; no account/content/upload/checkin/balance writes', results };
writeFileSync(new URL('../docs/community-boundary-probes.json', import.meta.url), JSON.stringify(report, null, 2) + '\n');
console.log(JSON.stringify(report, null, 2));
