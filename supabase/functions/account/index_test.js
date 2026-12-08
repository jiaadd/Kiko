import { createHandler } from "./index.js";

const uuid = "01234567-89ab-4def-8123-456789abcdef";
const session = { access_token: "access", refresh_token: "refresh", token_type: "bearer", expires_in: 3600, user: { id: uuid } };
const publicKey = "sb_publishable_test-public-key";
const secretKey = "sb_secret_test-service-key";
const jwt = (role) => `${btoa(JSON.stringify({ alg: "HS256", typ: "JWT" })).replaceAll("=", "")}.${btoa(JSON.stringify({ role })).replaceAll("=", "")}.signature`;
const legacyAnonKey = jwt("anon");
const legacyServiceKey = jwt("service_role");
const environment = (key) => ({
  SUPABASE_URL: "https://example.supabase.co",
  SUPABASE_PUBLISHABLE_KEYS: JSON.stringify({ default: publicKey }),
  SUPABASE_SECRET_KEYS: JSON.stringify({ default: secretKey }),
  SUPABASE_ANON_KEY: legacyAnonKey,
  SUPABASE_SERVICE_ROLE_KEY: legacyServiceKey,
})[key];
const legacyEnvironment = (key) => ({
  SUPABASE_URL: "https://example.supabase.co",
  SUPABASE_ANON_KEY: legacyAnonKey,
  SUPABASE_SERVICE_ROLE_KEY: legacyServiceKey,
})[key];
const modernInLegacyNames = (key) => ({
  SUPABASE_URL: "https://example.supabase.co",
  SUPABASE_ANON_KEY: publicKey,
  SUPABASE_SERVICE_ROLE_KEY: secretKey,
})[key];

function response(body, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: { "content-type": "application/json" } });
}

function request(body, additionalHeaders = {}) {
  return new Request("https://example.supabase.co/functions/v1/account", {
    method: "POST", headers: { apikey: publicKey, "content-type": "application/json", ...additionalHeaders }, body: JSON.stringify(body),
  });
}

function mocked(steps, time = 1000, selectedEnvironment = environment) {
  const paths = [];
  const handler = createHandler({ env: selectedEnvironment, now: () => time, fetcher: async (url, options) => {
    const path = new URL(url).pathname;
    paths.push({ path, body: options.body === undefined ? null : JSON.parse(options.body), headers: options.headers });
    const step = steps.shift();
    if (!step) throw new Error(`Unexpected upstream request: ${path}`);
    if (step.path !== path) throw new Error(`Expected ${step.path}, got ${path}`);
    // Every upstream read consumes a Response body; keep shared fixtures pristine.
    return step.result.clone();
  } });
  return { handler, paths };
}

const rate = { path: "/rest/v1/rpc/account_rate_limit", result: response(true) };
const badPassword = { path: "/auth/v1/token", result: response({ code: "invalid_credentials" }, 400) };
const numericBadPassword = { path: "/auth/v1/token", result: response({ code: 400, error_code: "invalid_credentials", msg: "Invalid login credentials" }, 400) };
const lookup = (exists) => ({ path: "/rest/v1/rpc/account_email_exists", result: response(exists) });

Deno.test("modern default keys use apikey only for Auth and service RPCs", async () => {
  const { handler, paths } = mocked([rate, { path: "/auth/v1/token", result: response(session) }, { path: "/rest/v1/rpc/account_deletion_pending", result: response(false) }]);
  const result = await handler(request({ action: "login", email: "a@example.com", password: "12345678" }));
  if (result.status !== 200 || paths[0].headers.apikey !== secretKey || paths[1].headers.apikey !== publicKey)
    throw new Error("Wrong modern upstream key");
  if (paths.some((entry) => "authorization" in entry.headers)) throw new Error("API key was sent as Bearer");
});

Deno.test("legacy JWT environment falls back and remains apikey-only", async () => {
  const { handler, paths } = mocked([rate, { path: "/auth/v1/token", result: response(session) }, { path: "/rest/v1/rpc/account_deletion_pending", result: response(false) }], 1000, legacyEnvironment);
  const result = await handler(request({ action: "login", email: "a@example.com", password: "12345678" }, { apikey: legacyAnonKey }));
  if (result.status !== 200 || paths[0].headers.apikey !== legacyServiceKey || paths[1].headers.apikey !== legacyAnonKey)
    throw new Error("Wrong legacy upstream key");
  if (paths.some((entry) => "authorization" in entry.headers)) throw new Error("Legacy key was sent as Bearer");
});

Deno.test("modern keys in legacy environment names use apikey only", async () => {
  const { handler, paths } = mocked([rate, { path: "/auth/v1/token", result: response(session) }, { path: "/rest/v1/rpc/account_deletion_pending", result: response(false) }], 1000, modernInLegacyNames);
  const result = await handler(request({ action: "login", email: "a@example.com", password: "12345678" }));
  if (result.status !== 200 || paths[0].headers.apikey !== secretKey || paths[1].headers.apikey !== publicKey)
    throw new Error("Modern keys in legacy names were not used");
  if (paths.some((entry) => "authorization" in entry.headers)) throw new Error("Modern key was sent as Bearer");
});

Deno.test("only server-resolved public keys are accepted", async () => {
  const { handler, paths } = mocked([]);
  const rejected = await handler(request({ action: "login", email: "a@example.com", password: "12345678" }, { apikey: secretKey }));
  if (rejected.status !== 401 || paths.length !== 0) throw new Error("Secret or unknown key was accepted");
  const legacyAccepted = mocked([rate, { path: "/auth/v1/token", result: response(session) }, { path: "/rest/v1/rpc/account_deletion_pending", result: response(false) }]);
  const accepted = await legacyAccepted.handler(request({ action: "login", email: "a@example.com", password: "12345678" }, { apikey: legacyAnonKey }));
  if (accepted.status !== 200 || legacyAccepted.paths[1].headers.apikey !== publicKey) throw new Error("Configured legacy public key rejected");
});

Deno.test("existing account with bad password stays an invalid-credentials failure", async () => {
  const { handler, paths } = mocked([rate, badPassword, lookup(true)]);
  const result = await handler(request({ action: "login", email: " Existing@Example.com ", password: "wrong pass" }));
  if (result.status !== 401 || (await result.json()).code !== "invalid_credentials") throw new Error("Wrong existing-account result");
  if (paths[1].body.email !== "existing@example.com" || paths[1].body.password !== "wrong pass") throw new Error("Input changed incorrectly");
});

Deno.test("numeric Auth status with symbolic invalid credentials keeps existing account at 401", async () => {
  const { handler, paths } = mocked([rate, numericBadPassword, lookup(true)]);
  const result = await handler(request({ action: "login", email: "existing@example.com", password: "wrong" }));
  const body = await result.json();
  if (result.status !== 401 || body.code !== "invalid_credentials" || body.message !== "Email or password is incorrect." || paths.length !== 3)
    throw new Error("Numeric Auth status lost invalid credentials");
});

Deno.test("numeric Auth status with symbolic invalid credentials offers unknown email registration", async () => {
  const { handler, paths } = mocked([rate, numericBadPassword, lookup(false)]);
  const result = await handler(request({ action: "login", email: "new@example.com", password: "password" }));
  const body = await result.json();
  if (result.status !== 200 || body.next_step !== "register" || body.email !== "new@example.com" || !body.registration_token || paths.length !== 3)
    throw new Error("Numeric Auth status lost registration challenge");
});

Deno.test("unknown email gets a ticket and registers with a confirmed admin account", async () => {
  const { handler: login } = mocked([rate, badPassword, lookup(false)]);
  const loginResult = await login(request({ action: "login", email: " NEW@Example.com ", password: " 12345678 " }));
  const envelope = await loginResult.json();
  if (loginResult.status !== 200 || envelope.next_step !== "register" || !envelope.registration_token) throw new Error("No registration ticket");
  const { handler: register, paths } = mocked([
    rate,
    { path: "/auth/v1/admin/users", result: response({ id: uuid }) },
    { path: "/auth/v1/token", result: response(session) },
  ]);
  const registered = await register(request({ action: "register", email: envelope.email, password: " 12345678 ", password_confirmation: " 12345678 ", registration_token: envelope.registration_token }));
  if (registered.status !== 200 || (await registered.json()).next_step !== "authenticated") throw new Error("Registration failed");
  if (paths[1].body.email_confirm !== true || paths[1].body.password !== " 12345678 ") throw new Error("Admin payload changed");
});

Deno.test("tampered and expired tickets are rejected before upstream calls", async () => {
  const { handler: login } = mocked([rate, badPassword, lookup(false)]);
  const ticket = (await (await login(request({ action: "login", email: "new@example.com", password: "12345678" }))).json()).registration_token;
  for (const value of [(ticket.startsWith("A") ? "B" : "A") + ticket.slice(1), ticket]) {
    const { handler, paths } = mocked([], value === ticket ? 1601 : 1000);
    const result = await handler(request({ action: "register", email: "new@example.com", password: "12345678", password_confirmation: "12345678", registration_token: value }));
    if (result.status !== 400 || (await result.json()).code !== "invalid_registration_token" || paths.length !== 0) throw new Error("Ticket should be rejected");
  }
});

Deno.test("password whitespace remains significant and mismatch is rejected", async () => {
  const { handler, paths } = mocked([rate, { path: "/auth/v1/token", result: response(session) }, { path: "/rest/v1/rpc/account_deletion_pending", result: response(false) }]);
  const result = await handler(request({ action: "login", email: "a@example.com", password: " password " }));
  if (result.status !== 200 || paths[1].body.password !== " password ") throw new Error("Password was trimmed");
  const bad = await handler(request({ action: "register", email: "a@example.com", password: "password1", password_confirmation: "password2", registration_token: "x" }));
  if ((await bad.json()).code !== "password_mismatch") throw new Error("Mismatch not rejected");
});

Deno.test("database rate denial stops Auth calls", async () => {
  const { handler, paths } = mocked([{ path: rate.path, result: response(false) }]);
  const result = await handler(request({ action: "login", email: "a@example.com", password: "12345678" }, { "cf-connecting-ip": "1.2.3.4" }));
  if (result.status !== 429 || (await result.json()).code !== "rate_limited" || paths.length !== 1 || paths[0].body.p_ip_hash !== null)
    throw new Error("Rate denial ignored or untrusted IP used");
});

Deno.test("Auth outage and non-credential errors never offer registration", async () => {
  for (const authResult of [
    response({ code: "email_not_confirmed" }, 400),
    response({ code: "unexpected_failure" }, 503),
    response({ code: 403, error_code: "user_banned", msg: "Raw ban detail" }, 403),
    response({ code: 400, error_code: "email_not_confirmed", msg: "Raw email detail" }, 400),
    response({ code: 503, error_code: "unexpected_failure", msg: "Raw outage detail" }, 503),
  ]) {
    const { handler, paths } = mocked([rate, { path: "/auth/v1/token", result: authResult }]);
    const result = await handler(request({ action: "login", email: "a@example.com", password: "12345678" }));
    const body = await result.json();
    if (result.status === 200 || paths.length !== 2 || body.next_step === "register" || body.message?.startsWith("Raw "))
      throw new Error("Non-credential Auth error offered registration or raw diagnostic");
  }
});

Deno.test("numeric Auth status maps banned and unconfirmed symbols to curated errors", async () => {
  for (const [errorCode, expectedCode] of [["user_banned", "account_disabled"], ["email_not_confirmed", "email_not_confirmed"]]) {
    const { handler } = mocked([rate, { path: "/auth/v1/token", result: response({ code: 400, error_code: errorCode, msg: "Raw detail" }, 400) }]);
    const result = await handler(request({ action: "login", email: "a@example.com", password: "12345678" }));
    const body = await result.json();
    if (result.status !== 403 || body.code !== expectedCode || body.message === "Raw detail") throw new Error(`Wrong mapping for ${errorCode}`);
  }
});

Deno.test("numeric duplicate admin error remains a conflict", async () => {
  const { handler: login } = mocked([rate, numericBadPassword, lookup(false)]);
  const ticket = (await (await login(request({ action: "login", email: "new@example.com", password: "password" }))).json()).registration_token;
  for (const adminError of [
    { code: 422, error_code: "email_exists", msg: "Raw duplicate detail" },
    { code: "user_already_exists", message: "Raw legacy detail" },
  ]) {
    const { handler: register, paths } = mocked([rate, { path: "/auth/v1/admin/users", result: response(adminError, 422) }]);
    const result = await register(request({ action: "register", email: "new@example.com", password: "password", password_confirmation: "password", registration_token: ticket }));
    const body = await result.json();
    if (result.status !== 409 || body.code !== "account_exists" || body.message !== "An account already exists for this email. Please log in." || paths.length !== 2)
      throw new Error("Duplicate admin error was not mapped to conflict");
  }
});

Deno.test("symbolic error_code takes precedence over a string code", async () => {
  const { handler, paths } = mocked([rate, { path: "/auth/v1/token", result: response({ code: "invalid_credentials", error_code: "user_banned" }, 403) }]);
  const result = await handler(request({ action: "login", email: "a@example.com", password: "12345678" }));
  if (result.status !== 403 || (await result.json()).code !== "account_disabled" || paths.length !== 2)
    throw new Error("Legacy code overrode symbolic Auth error_code");
});

Deno.test("malformed successful Auth payload is not returned as a session", async () => {
  const { handler } = mocked([rate, { path: "/auth/v1/token", result: response({ access_token: "only" }) }]);
  const result = await handler(request({ action: "login", email: "a@example.com", password: "12345678" }));
  if (result.status !== 503 || (await result.json()).code !== "auth_unavailable") throw new Error("Malformed session was accepted");
});

// Module7 SOURCE ONLY. Password proof must precede pending lookup, fail closed,
// and revoke the newly issued session without returning either token.
Deno.test("pending login revokes its fresh session and never returns credentials", async () => {
 for (const pending of [response(true), response({message:"private failure"},500)]) {
  const {handler,paths}=mocked([rate,{path:"/auth/v1/token",result:response(session)},
   {path:"/rest/v1/rpc/account_deletion_pending",result:pending},
   {path:"/auth/v1/logout",result:new Response(null,{status:204})}]);
  const r=await handler(request({action:"login",email:"a@example.com",password:"proof"}));
  const body=await r.json();
  if (r.status !== (pending.status===200?410:503) || body.session || JSON.stringify(body).includes(session.refresh_token)) throw new Error("Pending credentials leaked");
  if (paths.length!==4 || paths[2].body.p_user_id!==uuid || paths[3].headers.authorization!==`Bearer ${session.access_token}`) throw new Error("Fresh-session revocation binding failed");
 }
});
