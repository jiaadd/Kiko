const encoder = new TextEncoder();
const decoder = new TextDecoder();
const MAX_BODY = 16 * 1024;
const JSON_HEADERS = { "content-type": "application/json; charset=utf-8", "cache-control": "no-store" };

function reply(status, value) {
  return new Response(JSON.stringify(value), { status, headers: JSON_HEADERS });
}

function failure(status, code, message) {
  return reply(status, { code, message });
}

function bytesToBase64Url(bytes) {
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replaceAll("+", "-").replaceAll("/", "_").replace(/=+$/, "");
}

function base64UrlToBytes(value) {
  if (!/^[A-Za-z0-9_-]+$/.test(value)) throw new Error("Invalid base64url");
  const padded = value.replaceAll("-", "+").replaceAll("_", "/").padEnd(Math.ceil(value.length / 4) * 4, "=");
  return Uint8Array.from(atob(padded), (character) => character.charCodeAt(0));
}

function constantTimeEqual(left, right) {
  if (left.length !== right.length) return false;
  let difference = 0;
  for (let index = 0; index < left.length; index++) difference |= left[index] ^ right[index];
  return difference === 0;
}

async function digest(value) {
  return new Uint8Array(await crypto.subtle.digest("SHA-256", encoder.encode(value)));
}

function legacyJwtRole(value) {
  if (typeof value !== "string" || value.split(".").length !== 3) return null;
  try {
    return JSON.parse(decoder.decode(base64UrlToBytes(value.split(".")[1])))?.role ?? null;
  } catch { return null; }
}

function validKey(value, kind) {
  if (typeof value !== "string" || value.length === 0) return false;
  const prefix = kind === "public" ? "sb_publishable_" : "sb_secret_";
  const role = kind === "public" ? "anon" : "service_role";
  return (value.startsWith(prefix) && value.length > prefix.length) || legacyJwtRole(value) === role;
}

function resolveKey(env, modernName, legacyName, kind) {
  const modern = env(modernName);
  if (modern) {
    try {
      const value = JSON.parse(modern)?.default;
      const prefix = kind === "public" ? "sb_publishable_" : "sb_secret_";
      return typeof value === "string" && value.startsWith(prefix) && value.length > prefix.length ? value : null;
    } catch { return null; }
  }
  const legacy = env(legacyName);
  return validKey(legacy, kind) ? legacy : null;
}

async function hmac(key, value) {
  return new Uint8Array(await crypto.subtle.sign("HMAC", key, encoder.encode(value)));
}

async function deriveKey(serviceKey, purpose) {
  const root = await crypto.subtle.importKey("raw", encoder.encode(serviceKey), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const bytes = await hmac(root, `kiko/account/${purpose}/v1`);
  return crypto.subtle.importKey("raw", bytes, { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
}

function normalizeEmail(value) {
  if (typeof value !== "string") return null;
  const email = value.trim().toLowerCase();
  if (encoder.encode(email).length > 254 || email.length === 0 || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) return null;
  return email;
}

function validPassword(value, minimum) {
  return typeof value === "string" && Array.from(value).length >= minimum && Array.from(value).length <= 128;
}

async function readBody(request) {
  if (!/^application\/json(?:\s*;|\s*$)/i.test(request.headers.get("content-type") ?? "")) return null;
  const contentLength = request.headers.get("content-length");
  if (contentLength !== null && (!/^\d+$/.test(contentLength) || Number(contentLength) > MAX_BODY)) return null;
  if (!request.body) return null;
  const reader = request.body.getReader();
  const chunks = [];
  let total = 0;
  try {
    while (true) {
      const { value, done } = await reader.read();
      if (done) break;
      total += value.length;
      if (total > MAX_BODY) {
        await reader.cancel();
        return null;
      }
      chunks.push(value);
    }
    const body = new Uint8Array(total);
    let offset = 0;
    for (const chunk of chunks) { body.set(chunk, offset); offset += chunk.length; }
    const parsed = JSON.parse(decoder.decode(body));
    return parsed && typeof parsed === "object" && !Array.isArray(parsed) ? parsed : null;
  } catch {
    return null;
  }
}

async function upstream(fetcher, url, key, path, payload) {
  try {
    const response = await fetcher(new URL(path, url), {
      method: "POST",
      headers: { apikey: key, "content-type": "application/json" },
      body: JSON.stringify(payload),
      signal: AbortSignal.timeout(10000),
    });
    const text = await response.text();
    let data = null;
    try { data = JSON.parse(text); } catch { /* Invalid upstream JSON is handled below. */ }
    return { status: response.status, ok: response.ok, data };
  } catch {
    return { status: 503, ok: false, data: null };
  }
}

function validSession(data) {
  return data && typeof data === "object" &&
    typeof data.access_token === "string" && data.access_token.length > 0 &&
    typeof data.refresh_token === "string" && data.refresh_token.length > 0 &&
    typeof data.token_type === "string" && data.token_type.toLowerCase() === "bearer" &&
    Number.isFinite(data.expires_in) && data.expires_in > 0 &&
    data.user && typeof data.user.id === "string" && /^[0-9a-f-]{36}$/i.test(data.user.id);
}

async function issueTicket(email, key, now) {
  const payload = bytesToBase64Url(encoder.encode(JSON.stringify({ v: 1, action: "register", email, expires_at: now + 600 })));
  return `${payload}.${bytesToBase64Url(await hmac(key, payload))}`;
}

async function verifyTicket(ticket, email, key, now) {
  if (typeof ticket !== "string" || ticket.length > 1024) return false;
  const parts = ticket.split(".");
  if (parts.length !== 2) return false;
  try {
    const expected = await hmac(key, parts[0]);
    const signature = base64UrlToBytes(parts[1]);
    if (bytesToBase64Url(signature) !== parts[1] || !constantTimeEqual(signature, expected)) return false;
    const claims = JSON.parse(decoder.decode(base64UrlToBytes(parts[0])));
    return claims?.v === 1 && claims.action === "register" && claims.email === email &&
      Number.isInteger(claims.expires_at) && claims.expires_at > now && claims.expires_at <= now + 600;
  } catch { return false; }
}

function symbolicUpstreamCode(data) {
  for (const value of [data?.error_code, data?.code]) {
    if (typeof value === "string" && value.trim().length > 0) return value.trim();
  }
  return null;
}

function upstreamError(result) {
  const code = symbolicUpstreamCode(result.data);
  if (result.status === 429 || code === "over_request_rate_limit" || code === "over_email_send_rate_limit")
    return failure(429, "rate_limited", "Too many requests. Please try again later.");
  if (code === "user_banned") return failure(403, "account_disabled", "This account is unavailable.");
  if (code === "email_not_confirmed") return failure(403, "email_not_confirmed", "Please confirm your email before logging in.");
  if (code === "weak_password") return failure(400, "weak_password", "Choose a stronger password.");
  if (code === "email_address_invalid" || code === "validation_failed")
    return failure(400, "invalid_input", "Enter a valid email and password.");
  return failure(503, "auth_unavailable", "Account service is unavailable. Please try again later.");
}

export function createHandler({ env = (name) => Deno.env.get(name), fetcher = fetch, now = () => Math.floor(Date.now() / 1000) } = {}) {
  return async (request) => {
    if (request.method === "OPTIONS") return new Response(null, { status: 204 });
    if (request.method !== "POST") return failure(405, "method_not_allowed", "Use POST.");
    const anonKey = resolveKey(env, "SUPABASE_PUBLISHABLE_KEYS", "SUPABASE_ANON_KEY", "public");
    const serviceKey = resolveKey(env, "SUPABASE_SECRET_KEYS", "SUPABASE_SERVICE_ROLE_KEY", "secret");
    const url = env("SUPABASE_URL");
    if (!anonKey || !serviceKey || !url) return failure(503, "auth_unavailable", "Account service is unavailable. Please try again later.");
    const suppliedKey = request.headers.get("apikey") ?? "";
    const serverPublicKeys = [anonKey];
    const legacyPublicKey = env("SUPABASE_ANON_KEY");
    if (validKey(legacyPublicKey, "public") && legacyPublicKey !== anonKey) serverPublicKeys.push(legacyPublicKey);
    const suppliedDigest = suppliedKey.length <= 4096 ? await digest(suppliedKey) : null;
    let accepted = 0;
    for (const key of serverPublicKeys) accepted |= Number(constantTimeEqual(suppliedDigest ?? new Uint8Array(32), await digest(key)));
    if (!suppliedDigest || accepted === 0)
      return failure(401, "invalid_api_key", "Invalid API key.");
    const body = await readBody(request);
    if (!body) return failure(400, "invalid_request", "Send a JSON object no larger than 16 KiB.");
    if (body.action !== "login" && body.action !== "register") return failure(400, "invalid_action", "Unknown account action.");
    const email = normalizeEmail(body.email);
    if (!email || !validPassword(body.password, body.action === "register" ? 8 : 1))
      return failure(400, "invalid_input", "Enter a valid email and password.");
    if (body.action === "register") {
      if (typeof body.password_confirmation !== "string" || body.password_confirmation !== body.password)
        return failure(400, "password_mismatch", "Passwords do not match.");
      const ticketKey = await deriveKey(serviceKey, "registration-ticket");
      if (!await verifyTicket(body.registration_token, email, ticketKey, now()))
        return failure(400, "invalid_registration_token", "Registration link expired. Please try logging in again.");
    }
    const rateKey = await deriveKey(serviceKey, "rate-limit");
    const emailHash = bytesToBase64Url(await hmac(rateKey, `email:${email}`));
    const limited = await upstream(fetcher, url, serviceKey, "/rest/v1/rpc/account_rate_limit", {
      p_action: body.action, p_email_hash: emailHash, p_ip_hash: null,
    });
    if (!limited.ok || typeof limited.data !== "boolean")
      return failure(503, "auth_unavailable", "Account service is unavailable. Please try again later.");
    if (!limited.data) return failure(429, "rate_limited", "Too many requests. Please try again later.");
    if (body.action === "login") {
      const signIn = await upstream(fetcher, url, anonKey, "/auth/v1/token?grant_type=password", { email, password: body.password });
      if (signIn.ok) {
        if (!validSession(signIn.data)) return failure(503, "auth_unavailable", "Account service is unavailable. Please try again later.");
        // Password proof has succeeded. Only its actual Auth result selects the
        // pending check; no caller user ID or pre-proof account disclosure.
        const pending = await upstream(fetcher, url, serviceKey, "/rest/v1/rpc/account_deletion_pending", { p_user_id: signIn.data.user.id });
        if (!pending.ok || typeof pending.data !== "boolean" || pending.data) {
          // Revoke only the newly issued session, including fail-closed lookup
          // failure. Never include tokens or upstream details in this response.
          try {
            await fetcher(new URL("/auth/v1/logout?scope=local", url), {
              method: "POST", headers: { apikey: anonKey, authorization: `Bearer ${signIn.data.access_token}` },
              signal: AbortSignal.timeout(10000),
            });
          } catch { /* Access remains fenced by the database availability gate. */ }
          if (pending.ok && pending.data === true)
            return failure(410, "deletion_pending", "Account deletion has been requested. This account is unavailable.");
          return failure(503, "auth_unavailable", "Account service is unavailable. Please try again later.");
        }
        return reply(200, { next_step: "authenticated", session: signIn.data });
      }
      if (symbolicUpstreamCode(signIn.data) !== "invalid_credentials") return upstreamError(signIn);
      const exists = await upstream(fetcher, url, serviceKey, "/rest/v1/rpc/account_email_exists", { p_email: email });
      if (!exists.ok || typeof exists.data !== "boolean")
        return failure(503, "auth_unavailable", "Account service is unavailable. Please try again later.");
      if (exists.data) return failure(401, "invalid_credentials", "Email or password is incorrect.");
      const ticketKey = await deriveKey(serviceKey, "registration-ticket");
      return reply(200, { next_step: "register", email, registration_token: await issueTicket(email, ticketKey, now()) });
    }
    const created = await upstream(fetcher, url, serviceKey, "/auth/v1/admin/users", {
      email, password: body.password, email_confirm: true,
    });
    if (!created.ok) {
      if (["email_exists", "user_already_exists"].includes(symbolicUpstreamCode(created.data)))
        return failure(409, "account_exists", "An account already exists for this email. Please log in.");
      return upstreamError(created);
    }
    if (!created.data || typeof created.data.id !== "string")
      return failure(503, "auth_unavailable", "Account service is unavailable. Please try again later.");
    const signIn = await upstream(fetcher, url, anonKey, "/auth/v1/token?grant_type=password", { email, password: body.password });
    if (!signIn.ok || !validSession(signIn.data))
      return failure(503, "retry_login", "Account created. Please try logging in.");
    return reply(200, { next_step: "authenticated", session: signIn.data });
  };
}

if (import.meta.main) Deno.serve(createHandler());
