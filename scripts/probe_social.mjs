// Deployment boundary probes only. Never create users, messages, uploads or financial events.
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { writeFileSync } from 'node:fs';
const config = fileURLToPath(new URL('../Kiko/Resources/AppConfiguration.plist', import.meta.url));
const read = name => execFileSync('/usr/bin/plutil', ['-extract', name, 'raw', '-o', '-', config], { encoding: 'utf8' }).trim();
const base = read('SUPABASE_URL');
const key = read('SUPABASE_PUBLIC_KEY');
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
  if (!result.passed) throw new Error('Social boundary failed: ' + JSON.stringify(result));
}
const endpoint = '/functions/v1/social';
const id = '01234567-89ab-4def-8123-456789abcdef';
await probe('missing_api_key', endpoint, { action: 'conversations' }, [401], 'invalid_api_key', { apikey: '' });
await probe('missing_user_session', endpoint, { action: 'conversations' }, [401], 'invalid_session');
await probe('malformed_user_session', endpoint, { action: 'conversations' }, [401], 'invalid_session', { authorization: 'Bearer invalid' });
await probe('client_actor_spoof_rejected', endpoint, { action: 'conversations', user_id: id }, [400], 'invalid_input');
await probe('client_media_validation_spoof_rejected', endpoint, { action: 'send_message', conversation_id: id, id, body: 'boundary only', _media_validated: true }, [400], 'invalid_input');
await probe('client_storage_path_rejected', endpoint, { action: 'avatar_update', id, image_base64: '', _upload_path: 'foreign/object.jpg' }, [400], 'invalid_input');
await probe('anonymous_social_rpc_denied', '/rest/v1/rpc/social_action', {
  p_user_id: id, p_session_id: '11234567-89ab-4def-8123-456789abcdef', p_action: 'unread', p_payload: {}
}, [401, 403], null);
await probe('anonymous_event_session_rpc_denied', '/rest/v1/rpc/social_event_session', {}, [401, 403], null);
await probe('anonymous_message_rows_denied', '/rest/v1/social_messages?select=id&limit=1', null, [401, 403], null, {}, 'GET');
await probe('anonymous_event_rows_denied', '/rest/v1/social_events?select=id&limit=1', null, [401, 403], null, {}, 'GET');
const report = { project_ref: 'dmbxaalmrqnypjprlwbx', checked_at: new Date().toISOString(),
  scope: 'invalid input and unauthorized boundaries only; no users, messages, uploads, checkins or balance changes', results };
writeFileSync(new URL('../docs/social-boundary-probes.json', import.meta.url), JSON.stringify(report, null, 2) + '\n');
console.log(JSON.stringify(report, null, 2));
