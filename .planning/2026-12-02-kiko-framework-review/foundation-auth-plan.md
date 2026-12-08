# Kiko Foundation and Email Account Implementation

Spec: docs/项目框架与功能盘点.md and the user's confirmed email/login flow.

## Execution checkpoint (2026-12-02)

Tasks1–3 complete for implementation, static review, deployment and server boundary checks. Final migration20261202091410, account version4 ACTIVE,6/6 probes pass. Root's first legacy-key assumption and symbolic-error assumption were superseded by observed publishable runtime keys and numeric Auth code + error_code; final code handles both. No iOS build/run/typecheck, XCTest/Deno test execution, signup/successful login or recovery email round trip. Delivery limits and configuration prerequisites are in docs/第一模块-基础与账号.md. Next module: short-video community.

## Global constraints

- Work only in /Users/shangbao666/Desktop/Project/Kiko on codex/foundation-auth. Repository has no HEAD; no commits or pushes. No iOS build, tests, simulator or app runtime; static verification only.
- Native UIKit, Swift 5 language mode, iOS 16 minimum. English product UI. Ephemeral URLSession, no persistent business cache. Keychain stores credentials only, never password.
- Backend target: company account, Thingtill Org, Kiko project dmbxaalmrqnypjprlwbx in ap-southeast-1. Root alone applies reviewed cloud changes. No other cloud projects modified.
- No secrets in client or logs. Public anon API key allowed for compatibility with the pre-auth endpoint's API-key authentication. Server service role remains environment only.
- New email moves to explicit password confirmation; wrong password for an existing account stays login. Registration immediately creates a session; no email verification step. No fake data or claimed online capabilities.
- Missing legal URLs and SMTP/recovery redirect configuration must be clearly recorded in delivery; never invent contact/legal destinations. Root writes app config and project only.

## Task 1: Account backend

Own supabase/ and docs/account-api.md only. Read Global constraints above as repeated here: no iOS build/run, no cloud mutation, no commits. Verify current official Supabase Auth REST docs. Create a migration using official Supabase CLI `migration new`; acquire pinned official CLI in temporary folder if absent (do not install globally). Use no package dependency in function. Deno native fetch/WebCrypto.

Create public.profiles: id uuid FK auth.users on delete cascade, display_name bounded 1..40, avatar_url nullable, created_at and updated_at. Authenticated owner select/update only (public social profile visibility comes later); no client insert/delete or email column. Server trigger creates profile with non-identifying default Traveler and safely bounded display_name from signup metadata. Keep email lookup and limiter tables private, RLS enabled, no anon/authenticated grants.

Create service-role-only RPCs (explicit revoke PUBLIC/anon/authenticated, grant service_role) for email existence and atomic request limit. SECURITY DEFINER only where cross-schema access needed, fixed empty search_path; no unsafe exposed helper access. Login rate limits by HMAC email + trusted platform IP if present (do not trust arbitrary client x-forwarded-for; email limit always required); bound rate table retention. Use DB time. Limit 10 requests per email per 15min and register max 5 per email per hour. Never store raw emails/password in rate records. Favor native interval windows and atomic upsert. No SQL file/system reads.

Edge function name account, verify_jwt=false because it validates apikey against server SUPABASE_ANON_KEY (constant-time). No CORS wildcard required for native app; OPTIONS may be empty. Require POST JSON, body <=16KiB, known action, validated email <=254 bytes and password <=128 chars. Normalize email trim/lowercase, NEVER trim password. No PII/token/request logs.

POST /functions/v1/account body login: {action:"login",email,password}. Password grant REST sign-in; success {next_step:"authenticated",session:<Supabase password grant payload>}. On specifically invalid_credentials, service-only email lookup. Existing => HTTP401 {code:"invalid_credentials",message:"Email or password is incorrect."}; unknown =>200 {next_step:"register",email,registration_token}. Other Auth errors (disabled, unconfirmed, rate limit, unavailable) never cause registration. Unknown email signed ticket HMAC with server-only derived key from service_role, expires after 10min, scoped action/email, no password embedded.

register body {action:"register",email,password,password_confirmation,registration_token}. Match exact password/confirmation, min8, max128. Validate signed ticket expiry/email. Service admin create user email_confirm:true then sign in password, return authenticated envelope. Existing account race =>409 code account_exists (never overwrite). Profile trigger creates record. If admin create succeeds but sign-in fails, useful retry-login code without deleting account. Map server errors to safe English messages. No reset email or third party messages sent by this task.

Root handles recover via Supabase REST client in later task (no SMTP assumptions). Include config.toml function verify_jwt=false matching body authentication. Write backend boundary tests for invalid existing credentials, unknown -> ticket -> register, tampered/expired ticket, whitespace passwords, rate denial, failed upstream, auth payload validation. Tests may be written but not run; static TS syntax checks allowed. Report tests accurately.

Document all exact JSON envelopes/codes, schema access and required environment. Write report path provided by controller with changed files, static checks, concerns. Do not print secrets.

## Task 2: Native foundation, account client and UI

Root owns Kiko/, KikoTests/, scripts/, Kiko.xcodeproj/, config/app/ and shared README. Create UIKit App/Scene delegate and coordinator, gradient travel welcome, email login, explicit second-password registration, password show/hide, loading and recover-password form, recovery callback/update password, signed-in profile and logout. Use English error/empty states, Dynamic Type and scroll forms. No future module fake buttons. Live fetch profile on signed-in entry/retry/foreground. No persistent business data cache.

Use native URLSession REST to avoid alpha SDK/toolchain dependency. Public plist config has project URL, legacy anon compatibility key, optional Terms/Privacy URLs. Never hardcode made-up URLs. Unknown links handled as unavailable during development, delivery must call out URLs required before release. Keychain credentials only (access/refresh/expiry/userID), device-only unlocked accessibility. Serialized @MainActor auth state with generation guard across awaits prevents stale response restoring after logout. Single in-flight refresh task; cancel/deduplicate writes. Do not clear credentials on network failure; clear on confirmed invalid refresh or explicit logout. On restore refresh session and fetch user/profile live. Logout revokes server refresh where possible and clears local session regardless. Password recovery URL kiko://auth/callback, validate host/path/type, parse fragment access/refresh tokens with expiry, verify actual user via /auth/v1/user before updating password. Recovery tokens in memory until flow complete; cancellation must not authenticate automatically.

Add XCTest sources first for email normalization, preserved password spaces, login vs registration outcome, mismatched confirmation, session failure and logout generation race. Do not execute due user static-only preference. Generate Xcode project via installed Ruby xcodeproj, app bundle com.kiko.app, English, iPhone, iOS16, test target, no SDK deps. Include Info.plist URL scheme, photo/camera/mic permission strings only when module needs them (not now). No ATS arbitrary loads.

## Task 3: Review, cloud deployment, static verification, records

Fresh review backend + whole foundation for auth contracts/security/async correctness, fix findings. Root applies only reviewed migration to new Kiko project, deploy account function, then read RLS/grants/triggers and advisors, probe invalid-body/API-key endpoints only (no user signup/reset emails). Use key data without printing. Verify plist and pbxproj, project source references, JSON, Swift syntax parser only and TypeScript syntax only. No compiler/typecheck/build/test/runtime claims. Record cloud IDs and actual deployment state. Update README, task_plan, progress, findings with completed scope, static evidence, limitations, next module short videos. Keep tests explicitly unexecuted.
