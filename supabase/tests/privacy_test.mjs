import test from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {readFileSync} from 'node:fs';
import {handlePrivacy} from '../functions/privacy/core.js';
import {documents} from '../functions/privacy/documents.js';

const base = 'https://dmbxaalmrqnypjprlwbx.supabase.co/functions/v1/privacy';
const publicHeaders = {
  'cache-control': 'no-store',
  'content-security-policy': "default-src 'none'; frame-ancestors 'none'",
  'content-type': 'text/plain; charset=utf-8',
  'referrer-policy': 'no-referrer',
  'x-content-type-options': 'nosniff',
};
test('anonymous support GET serves help without reflecting request credentials or query data', async () => {
  const result = handlePrivacy(new Request(base + '/support'));
  assert.equal(result.status, 200);
  assert.deepEqual(Object.fromEntries(result.headers), publicHeaders);
  const body = await result.text();
  assert.ok(body.startsWith('Kiko Help & Support\n'));
  assert.ok(body.includes('yhxy@kiko.com'));
  assert.ok(body.includes(base + '/terms'));
  assert.ok(body.includes(base));
  assert.ok(Buffer.byteLength(body) < 131072);

  const personalized = handlePrivacy(new Request(base + '/support?email=private-probe@example.test&token=private-query-probe', {
    headers: {Authorization: 'Bearer private-auth-probe', Cookie: 'session=private-cookie-probe'},
  }));
  assert.equal(personalized.status, 200);
  assert.equal(await personalized.text(), body);
  assert.deepEqual(Object.fromEntries(personalized.headers), publicHeaders);
  assert.ok(!body.includes('private-'));
});
test('support HEAD has the same public headers as GET and an empty body', async () => {
  const result = handlePrivacy(new Request(base + '/support', {method: 'HEAD'}));
  assert.equal(result.status, 200);
  assert.deepEqual(Object.fromEntries(result.headers), publicHeaders);
  assert.equal((await result.arrayBuffer()).byteLength, 0);
});
test('support accepts only its canonical or local function path and a single trailing slash', async () => {
  const canonical = await handlePrivacy(new Request(base + '/support')).text();
  assert.ok(canonical.startsWith('Kiko Help & Support\n'));
  for (const url of [base + '/support/?ref=review', 'http://localhost/privacy/support']) {
    const result = handlePrivacy(new Request(url));
    assert.equal(result.status, 200);
    assert.equal(await result.text(), canonical);
  }
});
test('current climbing legal responses keep their published UTF8 bytes and complete headers', async () => {
  const snapshots = [
    {suffix: '', bytes: 7040, sha256: '925fd4f42c5ce6646dc0ae1c682a00c6799137e4187b28b0abe1e6d3c136b69d'},
    {suffix: '/terms', bytes: 6786, sha256: '383768a4ce1dd88fc30531dc4e045c5712da309dcc8371f35b3c34c9e9cbc1f9'},
  ];
  for (const {suffix, bytes, sha256} of snapshots) {
    const get = handlePrivacy(new Request(base + suffix));
    const payload = Buffer.from(await get.arrayBuffer());
    assert.equal(get.status, 200);
    assert.equal(payload.byteLength, bytes);
    assert.equal(createHash('sha256').update(payload).digest('hex'), sha256);
    assert.deepEqual(Object.fromEntries(get.headers), publicHeaders);
    const head = handlePrivacy(new Request(base + suffix, {method: 'HEAD'}));
    assert.equal(head.status, 200);
    assert.deepEqual(Object.fromEntries(head.headers), publicHeaders);
    assert.equal((await head.arrayBuffer()).byteLength, 0);
  }
});
test('anonymous privacy returns the current English climbing policy with all 9 sections', async () => {
  const result = handlePrivacy(new Request(base));
  assert.equal(result.status, 200);
  const body = await result.text();
  assert.equal(body, documents.privacy);
  assert.ok(body.startsWith('Kiko Privacy Policy\n'));
  assert.match(body, /Version 3\.0/);
  assert.equal((body.match(/^\d+\. /gm) || []).length, 9);
  assert.match(body, /climbing and lifestyle/);
  assert.match(body, /yhxy@kiko\.com/);
  assert.ok(!body.includes('<html'));
});
test('terms returns its own body and public crosslink', async () => {
  const result = handlePrivacy(new Request(base + '/terms'));
  assert.equal(result.status, 200);
  assert.equal(await result.text(), documents.terms);
  assert.ok(documents.terms.startsWith('Kiko User Agreement\n'));
  assert.equal((documents.terms.match(/^\d+\. /gm) || []).length, 9);
  assert.ok(documents.terms.includes('(' + base + ')'));
  assert.ok(documents.privacy.includes('(' + base + '/terms)'));
  assert.ok(!documents.terms.includes('privacy.html'));
});
test('terms describe email Continue and automatic registration without a second confirmation screen', () => {
  assert.match(documents.terms, /Version 3\.1/);
  assert.ok(documents.terms.includes('tap Continue'));
  assert.ok(documents.terms.includes('a new email automatically creates an account using that password'));
  assert.ok(documents.terms.includes('at least 8 characters'));
  assert.ok(!documents.terms.includes('explicit registration and password confirmation'));
});
test('GET and HEAD disable caching and MIME guessing', async () => {
  for (const path of ['', '/terms']) {
    const get = handlePrivacy(new Request(base + path));
    const head = handlePrivacy(new Request(base + path, {method: 'HEAD'}));
    assert.equal(head.status, 200);
    assert.equal(await head.text(), '');
    assert.equal(get.headers.get('content-type'), 'text/plain; charset=utf-8');
    for (const result of [get, head]) {
      assert.equal(result.headers.get('cache-control'), 'no-store');
      assert.equal(result.headers.get('x-content-type-options'), 'nosniff');
      assert.equal(result.headers.get('referrer-policy'), 'no-referrer');
    }
  }
});
test('write methods cannot modify public documents', async () => {
  for (const suffix of ['', '/terms', '/support']) {
    for (const method of ['POST', 'PUT', 'PATCH', 'DELETE', 'OPTIONS']) {
      const result = handlePrivacy(new Request(base + suffix, {method}));
      assert.equal(result.status, 405);
      assert.deepEqual(Object.fromEntries(result.headers), {...publicHeaders, allow: 'GET, HEAD'});
      assert.equal(await result.text(), 'Method not allowed.\n');
    }
  }
});
test('unknown document paths fail closed with 404', async () => {
  for (const suffix of ['/unknown', '/terms/unknown', '/terms.html', '/terms//', '/support/unknown', '/support.html', '/support//', '/Support', '/support/terms']) {
    const get = handlePrivacy(new Request(base + suffix));
    assert.equal(get.status, 404);
    assert.equal(await get.text(), 'Document not found.\n');
    assert.deepEqual(Object.fromEntries(get.headers), publicHeaders);
    const head = handlePrivacy(new Request(base + suffix, {method: 'HEAD'}));
    assert.equal(head.status, 404);
    assert.equal(await head.text(), '');
    assert.deepEqual(Object.fromEntries(head.headers), publicHeaders);
  }
});
test('query strings and a single trailing slash preserve the selected document', async () => {
  assert.equal(await handlePrivacy(new Request(base + '/?ref=review')).text(), documents.privacy);
  assert.equal(await handlePrivacy(new Request(base + '/terms/?ref=review')).text(), documents.terms);
  assert.equal(await handlePrivacy(new Request('http://localhost/privacy/terms')).text(), documents.terms);
});
test('public protocol body remains within native UTF8 response limit', () => {
  for (const body of Object.values(documents)) {
    assert.ok(Buffer.byteLength(body) < 131072);
    assert.ok(!body.includes('HALA'));
    assert.ok(!body.includes('HIHEY'));
  }
});
test('configuration uses this project and the public function is explicitly anonymous', () => {
  const config = readFileSync(new URL('../../Kiko/Resources/AppConfiguration.plist', import.meta.url), 'utf8');
  assert.ok(config.includes('<key>PRIVACY_URL</key><string>' + base + '</string>'));
  assert.ok(config.includes('<key>TERMS_URL</key><string>' + base + '/terms</string>'));
  const functions = readFileSync(new URL('../config.toml', import.meta.url), 'utf8');
  assert.match(functions, /\[functions\.privacy\]\s*verify_jwt = false/);
});


test('media credits stay publicly available outside post captions and retain immutable attribution', async () => {
  const result = handlePrivacy(new Request(base + '/media-credits'));
  assert.equal(result.status, 200);
  assert.deepEqual(Object.fromEntries(result.headers), publicHeaders);
  const body = await result.text();
  for (const value of ['Kiko Media Credits', 'Cryptic C62', 'Dong Hoon Jung', 'CC BY-SA', '1f7c1244-e67e-40f3-add5-19406a18b8bf']) assert.ok(body.includes(value));
  const head = handlePrivacy(new Request(base + '/media-credits', {method: 'HEAD'}));
  assert.equal(head.status, 200); assert.equal(await head.text(), '');
  assert.equal(handlePrivacy(new Request(base + '/media-credits', {method: 'POST'})).status, 405);
  assert.equal(handlePrivacy(new Request(base + '/media-credits/extra')).status, 404);
  const personalized = await handlePrivacy(new Request(base + '/media-credits?token=private-probe', {headers: {Authorization: 'Bearer private-probe'}})).text();
  assert.equal(personalized, body); assert.ok(!body.includes('private-probe'));
  const support = await handlePrivacy(new Request(base + '/support')).text();
  assert.ok(support.includes(base + '/media-credits'));
  assert.ok(support.includes(body));
});
