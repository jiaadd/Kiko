// Negative boundaries only. Never creates users/reports, contacts email, or performs a moderation action.
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { writeFileSync } from 'node:fs';
const configuration = fileURLToPath(new URL('../Kiko/Resources/AppConfiguration.plist', import.meta.url));
const read = name => execFileSync('/usr/bin/plutil', ['-extract', name, 'raw', '-o', '-', configuration], { encoding: 'utf8' }).trim();
const base = read('SUPABASE_URL');
const key = read('SUPABASE_PUBLIC_KEY');
if (base !== 'https://dmbxaalmrqnypjprlwbx.supabase.co') throw new Error('Unexpected project');
const endpoint = '/functions/v1/support';
const id = '01234567-89ab-4def-8123-456789abcdef';
const results = [];
async function probe(name, body, status, code, headers = {}, method = 'POST') {
  const response = await fetch(base + endpoint, {
    method, headers: { apikey: key, 'content-type': 'application/json', ...headers },
    ...(method === 'GET' ? {} : { body: JSON.stringify(body) }), signal: AbortSignal.timeout(20000)
  });
  const data = await response.json();
  const result = { name, status: response.status, code: data.code ?? null,
    passed: response.status === status && data.code === code };
  results.push(result);
  if (!result.passed) throw new Error('Support boundary failed: ' + JSON.stringify(result));
}
await probe('wrong_method', null, 405, 'method_not_allowed', {}, 'GET');
await probe('missing_api_key', { action: 'bootstrap' }, 401, 'invalid_api_key', { apikey: '' });
await probe('missing_user_session', { action: 'bootstrap' }, 401, 'invalid_session');
await probe('malformed_user_session', { action: 'bootstrap' }, 401, 'invalid_session', { authorization: 'Bearer invalid' });
// Auth-before-body: these bodies are NOT validated without a user session.
// Authenticated allowlist rejection is covered only by unexecuted support_test.js source.
await probe('anonymous_owner_injection_authentication_denied', {action:'reports',user_id:id},401,'invalid_session');
await probe('anonymous_status_injection_authentication_denied', {action:'report',id,source:'video',status:'resolved'},401,'invalid_session');
await probe('anonymous_ambiguous_cursor_authentication_denied', {action:'reports',cursor:{timestamp:'bad',id}},401,'invalid_session');
// Raw malformed JSON/oversized bodies still require real Auth first.
for (const body of ['{','x'.repeat(40000)]) {
 const response=await fetch(base+endpoint,{method:'POST',headers:{apikey:key,'content-type':'application/json'},body,signal:AbortSignal.timeout(20000)});
 const data=await response.json();const passed=response.status===401&&data.code==='invalid_session';results.push({name:'anonymous_raw_body_denied',status:response.status,code:data.code,passed});if(!passed)throw new Error('Auth-before-body boundary failed');
}
for (const [name, body] of [
  ['support_action', {p_user_id:id,p_session_id:id,p_action:'bootstrap',p_payload:{}}],
  ['support_review_report', {p_operation_id:id,p_source:'video',p_report_id:id,p_expected_status:'pending',p_new_status:'reviewing',p_action:'none',p_operator_id:'anonymous-denial-probe',p_private_note:'',p_restriction_until:null}]
]) {
  const response = await fetch(base + '/rest/v1/rpc/' + name, {
    method: 'POST', headers: { apikey: key, 'content-type': 'application/json' },
    body: JSON.stringify(body), signal: AbortSignal.timeout(20000)
  });
  const data = await response.json();
  const result = { name: 'anonymous_' + name + '_denied', status: response.status, code: data.code ?? null,
    passed: [401, 403].includes(response.status) && data.code === '42501' };
  results.push(result);
  if (!result.passed) throw new Error('Support RPC boundary failed: ' + JSON.stringify(result));
}
const report = { project_ref: 'dmbxaalmrqnypjprlwbx', checked_at: new Date().toISOString(),
  scope: 'anonymous authentication/API-key/method/RPC denials only; malformed bodies establish no authenticated field-validation coverage; no users, reports, email, moderation or account changes', results };
writeFileSync(new URL('../docs/support-boundary-probes.json', import.meta.url), JSON.stringify(report, null, 2) + '\n');
console.log(JSON.stringify(report, null, 2));
