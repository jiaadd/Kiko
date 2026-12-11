# Local B relay evidence — 2026-12-10

Scope: `/Users/shangbao666/Desktop/Project/Kiko`, existing Supabase project `dmbxaalmrqnypjprlwbx` (Kiko, ap-southeast-1). Additive local QA entry for bundle `im.seex.sao2`. Existing production functions, account configuration and native app files were not changed by this task.

## Files

- `supabase/functions/local-entry-start/{index.js,core.mjs,security.mjs}`
- `supabase/functions/local-entry-confirm/{index.js,core.mjs}`
- `supabase/migrations/20261210040000_new_b_relay.sql`
- `supabase/tests/b_relay_test.mjs`
- `supabase/tests/b_relay_regression.sql`
- This evidence file. Parent owns `supabase/config.toml` and shared planning files.

The migration's local filename follows the existing local routing filename `20261210030000`. Supabase management assigned remote version `20261210024449`, name `new_b_relay`. CLI is absent from PATH; parent approved the existing repository filename convention. No branch, project, paid resource, commit or push was created.

## HTTP contract

- POST `local-entry-start`: exactly `{bundleId,appVersion,deviceNo}`. Checks configured public key, Auth-verified JWT identity, live session and service-only `qa_entry_route` B result. Returns original valid upstream success JSON text without rewriting other fields or numeric precision. Requires integer code 0, nonempty channel and a WSS Socket address. The optional support field is preserved verbatim, including null, empty or non-HTTPS values; the client decides whether to adopt a usable HTTPS address. A accounts receive 403 before any upstream call. Failures never route to A.
- Startup upstream POST: `https://kiko.kikoyhxy.top/v4/gj2ao57p/qjal7lga0`, exactly `{lg3m7f8d:appVersion,g51usk3ix9:deviceNo,mt57f5gx:2}`.
- POST `local-entry-confirm`: exactly `{bundleId,appVersion,deviceNo,orderCode,productId,transactionId,payload,environment}`. Environment is exactly `Sandbox` or `Production`. Nonblank order and SKU strings retain their original bytes, including surrounding newline/tab characters; whitespace-only strings remain invalid. Frozen envelope, original owner, order, SKU and Apple transaction bind durably before a new 202 or repeat 200. Returns `{accepted:true,registrationId,deliveryStatus}`. Binding conflicts receive 409; persistence/auth failures receive non-2xx. A repeated accepted binding remains 2xx even if upstream rejected it or requires reconciliation.
- Confirm upstream POST: `https://kiko.kikoyhxy.top/v4/o2rg58vy`, exactly `{lg3m7f8d:appVersion,g51usk3ix9:deviceNo,fnpwczue:transactionId,jopqqh4z:payload,z3xe7ik0y0:orderCode}`.
- Outgoing headers are constructed from JSON Content-Type and Accept only. Redirects fail. No APNs value, App ID, email, Auth token, Supabase key or unverified IP header is forwarded. No verified ingress IP source was established, so X-Real-IP is omitted.

## Durable delivery and reconciliation

Private RLS tables retain frozen envelopes, immutable ownership columns, attempt metadata, hashed wake capabilities and reconciliation evidence references. Seven new functions use SECURITY INVOKER and have no anon/authenticated EXECUTE grant. The runtime cannot update owner/order/SKU/transaction/frozen receipt columns. Ownership tombstones do not disappear on Auth account deletion.

Since migration `20261211021558_immediate_b_relay_dispatch`, first durable acceptance queues one capability-only dispatch in the same database transaction, removing the wait for the next minute. Duplicate acceptances do not queue another wake. Cron `kiko-local-b-relay` still runs `private.local_b_relay_tick()` every minute as postgres for recovery. Existing pg_net tables have PUBLIC privileges; therefore pg_net carries only a short-lived one-time wake capability, never a receipt or service credential. Internal POST `local-entry-confirm/dispatch` consumes the capability, privately claims at most five pending orders (aggregate bounded below the Edge RPC byte limit), and durably marks each attempt sending before its upstream fetch. Concurrent or repeated begins cannot send twice.

- `pending`/`reserved`: not yet sent. Lost reserved workers resume after lease expiry with bounded backoff; eight safe failures become `retry_exhausted`.
- `sending`: a durable send marker exists. Missing worker results after expiry become `unknown`.
- `confirmed`: upstream HTTP 2xx with integer business code 0. This is not proof of credit.
- `rejected`: upstream HTTP 2xx with a nonzero integer business code. It is not automatically resent.
- `unknown`: transport ambiguity, non-2xx, malformed result or a lost post-send result. It is never automatically resent.

Operator-only `private.local_b_relay_reconcile(registration_id,expected_lease_id,resolution,evidence_reference)` records independent evidence. Resolution `not_delivered` explicitly authorizes requeueing the unchanged original envelope; `confirmed`/`rejected` record a verified outcome. An arbitrary timeout is not evidence of non-delivery. No upstream query/idempotency guarantee has been established, so ambiguous orders require this external reconciliation. Receipts and credentials must not be placed in evidence references or logs.

## Verification

- Initial `node --test supabase/tests/b_relay_test.mjs`: 31 tests, 30 failed and 1 passed against missing behavior (test-local 501 fallback), as expected. Implementation then passed all 31. A maximum-size receipt test raised the final targeted count to 32, all passing.
- Large-batch SQL regression first failed with `Claim batch exceeds the edge response byte limit`, then passed after aggregate byte bounding.
- SQL migration plus regression executed inside BEGIN/ROLLBACK before deployment, then the regression passed again after deployment under real service_role/anon/authenticated roles. Tests cover ownership/order/SKU/transaction/receipt/version conflicts, duplicate acceptance, live-session and A rejection, one-time capabilities, lease CAS, safe retry, unknown reconciliation, late-result fencing, private grants, RLS and large batches. All synthetic rows rolled back; no Auth accounts were modified and no upstream HTTP was invoked.
- All nine Node backend test files: 114 passed, zero failed.
- Existing 17-file Deno backend suite: 166 passed, four integration cases ignored. Initial invocations failed on the omitted commerce import map, then the existing lock's absent `npm:postgres@3.4.5`. The already-running final invocation used the existing config with a copied temporary lock at `/tmp/kiko-b-relay-deno.lock`; repository locks were not edited. No further broad testing was performed after the parent narrowed verification.
- `/tmp/kiko-codemagic-config/deno check` for both new entrypoints; Node syntax checks; `git diff --check`: passed. No native build, app launch, simulator, installation or real purchase was performed.

## Deployment and observed online checks

- Current `local-entry-start` v2 ACTIVE, verify_jwt false because the body performs public key plus Auth verification. Deployed SHA: `e8cfdef41dfdca12030d6102d6042e4ec2b7034f24932c06daf559c9c361eda5`.
- Current `local-entry-confirm` v2 ACTIVE, verify_jwt false with strict client authentication and a separate one-time internal capability path. Deployed SHA: `4c73e4b5c0c6c505b5312197b3c8ab5fb4a887ab24a7b618c5dfae655d974227`.
- Initial v1 deployed HTTP: both GETs 405; startup missing public key 401; Release bundle 400; malformed confirm body 400; invalid internal wake capability 403. All responses use no-store.
- Cron successful at 02:45 and 02:46 UTC on 2026-12-10. Ledger/attempt/reconciliation row counts remain zero after tests.
- Postdeployment advisor has only the four expected new INFO notices for private RLS tables without client policies. Existing WARNs remain: `public.social_event_session` SECURITY DEFINER execution and disabled leaked-password protection. Neither was changed. See [database linter](https://supabase.com/docs/guides/database/database-linter?lint=0029_authenticated_security_definer_function_executable) and [password protection](https://supabase.com/docs/guides/auth/password-security#password-strength-and-leaked-password-protection).

No usable authenticated B access token was handled by this task. Actual signed-account Edge startup, upstream startup fields, WSS subscription, H5 behavior, Apple receipt verification, upstream confirmation and credit remain unverified externally. SQL positive authorization and controlled HTTP dependencies are verified; HTTP 2xx acceptance must not be described as credit.

Current Supabase [changelog](https://supabase.com/changelog/45329-breaking-change-tables-not-exposed-to-data-and-graphql-api-automatically), [function authentication](https://supabase.com/docs/guides/functions/auth), and [pg_net documentation](https://supabase.com/docs/guides/database/extensions/pg_net) were checked before implementation. Supplied upstream HTTP and purchase references and frozen `.private/fulu/38404916/contract.json` were read; contract/templates were not changed.

## Fresh review fixes — 2026-12-10

The fresh reviewer identified two P2 response/field-preservation defects in v1. These corrections supersede the earlier optional-HTTPS server validation and shared control-character validation for order/SKU strings.

- Optional support preservation: new regression failed with null returning 502 instead of 200. The relay now preserves missing/null/empty/non-HTTPS and other optional JSON values unchanged while continuing to reject invalid required room/WSS configuration. The full relay file then passed 33 tests.
- Original order/SKU strings: two new regressions failed with 400 instead of 202 for surrounding newline/tab. Field-specific string, length and nonblank checks now preserve the original values passed to the durable acceptance RPC. Whitespace-only values still fail. Final targeted relay + existing routing tests pass **46/46** (35 relay + 11 routing).
- Node syntax, both Deno entrypoint checks and diff whitespace check pass. Shared `security.mjs`, migrations, SQL regressions and other endpoints were not changed by these fixes.
- Only start and confirm were redeployed to v2. Previous v1 SHA values remain historical: start `3b0cbd67bb3a945b8221b713fceab72df540af1da2ee20e61284104ee08c7a82`; confirm `59ddf2bc28443ad8c49b912200dc1410823390c84f63ac7a65c24715f7d03bf1`.
- No actual upstream startup, order, receipt or purchase request was used for these corrections. The external verification boundaries above remain unchanged.
