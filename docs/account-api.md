# Kiko account API

The native app calls `POST /functions/v1/account` with `apikey: <project publishable key>` and `Content-Type: application/json`. The function has `verify_jwt = false` so it validates the `apikey` header itself with a constant-time digest comparison against public keys supplied by the server environment. The secret key stays inside the Edge Function. Requests must contain a JSON object of at most 16 KiB. Email is trimmed and lowercased, while password bytes are passed through unchanged. Email is at most 254 UTF-8 bytes; passwords are at most 128 Unicode characters. Registration requires at least eight characters.

## Login

Request:

```json
{"action":"login","email":"person@example.com","password":"secret password"}
```

Successful existing account, HTTP 200:

```json
{"next_step":"authenticated","session":{"access_token":"...","token_type":"bearer","expires_in":3600,"refresh_token":"...","user":{"id":"..."}}}
```

`session` is the complete Supabase password-grant payload, with its native snake_case fields. The function requires nonempty access and refresh tokens, bearer token type, positive expiry, and a user ID before returning it.

Unknown email after a specific Supabase `invalid_credentials` response, HTTP 200:

```json
{"next_step":"register","email":"person@example.com","registration_token":"..."}
```

The ticket is signed with an HMAC key derived server-side from the resolved secret or legacy service-role key. It contains only version, register action, normalized email, and expiry. It expires after ten minutes. It is not an account or session token. Login with the wrong password for an existing account returns HTTP 401:

```json
{"code":"invalid_credentials","message":"Email or password is incorrect."}
```

Other Auth errors, including disabled accounts, unconfirmed email, rate limiting, and outages, never trigger registration.

Supabase Auth can return an error such as `{ "code": 400, "error_code": "invalid_credentials", "msg": "..." }`; older responses may use a string `code`. The function prefers a nonempty string `error_code`, then a nonempty string `code`. A numeric HTTP `code` is never treated as a symbolic error. Registration is offered only after the specific `invalid_credentials` symbol and a successful email-existence lookup showing no account. Upstream `msg` is never returned as client copy.

## Registration

Request:

```json
{"action":"register","email":"person@example.com","password":"secret password","password_confirmation":"secret password","registration_token":"..."}
```

The password and confirmation must match exactly, including leading and trailing whitespace. The function validates the signed ticket for the same normalized email, creates a user through the Supabase Auth Admin API with `email_confirm: true`, then performs a password grant and returns the authenticated envelope above. The database trigger creates a default profile. A duplicate account race returns HTTP 409 `account_exists`; it never changes an existing account or password. If the user was created but the subsequent sign-in fails, HTTP 503 `retry_login` tells the app to offer login again. The function does not delete the newly created account.

## Errors

All function errors use `{ "code": "...", "message": "..." }` with safe English text. The following codes are part of the client contract:

| HTTP | Code | Meaning |
| --- | --- | --- |
| 400 | `invalid_request` | Missing/invalid JSON content type or object, malformed JSON, or body over 16 KiB. |
| 400 | `invalid_action` | Action is not `login` or `register`. |
| 400 | `invalid_input` | Invalid email or password length. |
| 400 | `weak_password` | Supabase rejects the password strength. |
| 400 | `password_mismatch` | Registration passwords differ. |
| 400 | `invalid_registration_token` | Ticket is missing, changed, expired, or for another email. |
| 401 | `invalid_api_key` | Missing or incorrect `apikey` header. |
| 401 | `invalid_credentials` | Existing account and incorrect login credentials. |
| 403 | `account_disabled` | Supabase reports a banned user. |
| 403 | `email_not_confirmed` | Supabase reports an unconfirmed email. |
| 405 | `method_not_allowed` | Method is not POST; OPTIONS returns empty 204. |
| 409 | `account_exists` | Registration raced with an account already present. |
| 429 | `rate_limited` | Account limiter or Supabase Auth denied further requests. |
| 503 | `auth_unavailable` | Configuration, database, network, Auth, or payload validation failure. |
| 503 | `retry_login` | Admin creation succeeded but password sign-in did not. |

No CORS wildcard is emitted. This endpoint is intended for the native app.

## Database boundary

`public.profiles` has `id` (UUID FK to `auth.users` with cascade delete), `display_name` (1–40 non-control, nonblank characters), nullable `avatar_url`, `created_at`, and `updated_at`. Its RLS policies and column grants allow authenticated owners to select their own row and update only display name and avatar URL. Clients cannot insert or delete profiles. The auth-user insert trigger creates a profile with `Traveler` unless valid bounded signup metadata supplies a display name. There is no email column in profiles.

`private.account_rate_limits` stores only keyed HMAC digests, action buckets, time windows, and counts; it has RLS and no anon/authenticated grants. Email lookup reads Supabase's non-exposed `auth.users` table; no second email table is created. `public.account_email_exists` and `public.account_rate_limit` are callable only by `service_role` after explicit execute revokes. They use fixed empty SQL search paths. The rate function uses database time and atomic upsert: 10 login requests per email per 15-minute fixed window and 5 registration requests per email per hour. The SQL RPC supports optional IP buckets, but the Edge Function currently passes `p_ip_hash: null`; no request header is treated as a trusted client IP. IP limits are inactive until the deployment path provides a verified, overwritten platform source. Old buckets are deleted on subsequent limiter calls after two hours.

## Runtime configuration

The hosted Edge runtime must provide `SUPABASE_URL` and public/secret API keys. The function prefers `SUPABASE_PUBLISHABLE_KEYS` and `SUPABASE_SECRET_KEYS`, each a JSON object with a `default` key (`sb_publishable_...` and `sb_secret_...`). If either modern variable is absent, it falls back for that key to `SUPABASE_ANON_KEY` or `SUPABASE_SERVICE_ROLE_KEY`. A legacy-named variable can contain either a modern key or a legacy JWT. When both public variables are available, the function accepts either server-provided public key from the native app; outgoing calls use the modern default. It never accepts a caller-supplied key outside that server-resolved set. All upstream Auth and PostgREST calls send the selected key on `apikey` only. The secret key is never bundled into the app. Keep the native client on the project's default publishable key. Deploy the database migration before the function, and deploy the function with `supabase/config.toml` so `verify_jwt = false` is active. The migration creates profiles for future Auth inserts and assumes the verified new project has no existing users. The database migration and account function have been deployed to the Kiko project by the root agent; the deployment state is recorded in [第一模块-基础与账号.md](第一模块-基础与账号.md). This error-envelope fix still requires deployment and runtime verification before claiming the unknown-email signup flow works.

The app's password recovery is a separate Supabase Auth `/auth/v1/recover` flow and needs its own email-delivery setup; this function neither sends recovery email nor assumes SMTP is configured.

References: [Supabase password Auth](https://supabase.com/docs/guides/auth/passwords), [Auth error codes](https://supabase.com/docs/guides/auth/debugging/error-codes), [Admin create user](https://supabase.com/docs/reference/javascript/auth-admin-createuser), [Function configuration](https://supabase.com/docs/guides/functions/function-configuration), [Edge secrets](https://supabase.com/docs/guides/functions/secrets), [new API key migration](https://supabase.com/docs/guides/getting-started/migrating-to-new-api-keys), [authorization headers](https://supabase.com/docs/guides/functions/auth-headers), [Auth Admin key header](https://supabase.com/kb/troubleshooting/auth-error-401-unauthorized_missing_api_key-on-admin-endpoints-ac2afd).
