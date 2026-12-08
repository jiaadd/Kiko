# Push operations and acceptance boundary

## Present state

Reviewed source and default-disabled backend deployed on2026-12-03. SQL enabled=false, topic com.kiko.app; push/push-detach/push-worker v1 ACTIVE. Deployment/source/ACL readbacks, anonymous denials and naturally scheduled empty cron are recorded in push-deployment.json. No valid wake, actual registration or Apple/provider request was performed. This source phase executed no regression bodies or native build. Later user-authorized runtime acceptance has a separate record; it does not change historical static evidence. Readiness is not Apple authentication, HTTP/2 or physical delivery proof.

## Configuration

Reviewed deployment is owned by the root task. Deploy only the new append-only
migration and `push`, `push-detach`, `push-worker` with their exact config.toml
entries (`verify_jwt=false`: handlers implement appropriate authentication).
Do not edit/redeploy any existing Edge/migration or reschedule unrelated jobs.
No provider key belongs in PostgreSQL, mobile code, files/logs/queue or readbacks.

A trusted operator separately provisions Supabase Secrets `APNS_TEAM_ID`
(10 uppercase alphanumerics), `APNS_KEY_ID` (10 uppercase alphanumerics),
`APNS_PRIVATE_KEY` (PKCS8 PEM P-256 signing key). Shape validation never signs or
contacts Apple. Enable using service-only `push_configure(true)` only after
reviewed external configuration. Disable with `push_configure(false)`; user
status/unregister/resolve remain live. SQL cannot infer Edge provider readiness.
No custom provider host/topic is accepted. Signing/profile/APNs entitlement and
actual device acceptance remain external tasks.

The adapter lazily creates `Deno.createHttpClient({http1:false,http2:true})`,
no fallback. JWT ES256 iss/iat/kid cached<=50minutes for one adapter lifetime,
never printed. Unsupported/missing HTTP2 API makes configured false; unsupported
client creation/network leaves retry work and never accepted. Hosted Edge HTTP/2
compatibility and APNs credential validity need explicit later acceptance.

## Privacy, queue and dispatch

Only controlled social_messages/social_notifications INSERTs create events while
enabled and eligible live devices exist. No call/VoIP/background content payload.
The exact lockscreen JSON is
`{aps:{alert:{title:"Kiko",body:"You have a new notification."},sound:"default"},event_id:UUID}`.
No text, badge, user, actor, target, image path or private content appears.
Use fixed Apple sandbox/production hosts, alert priority10, collapseID eventUUID,
expiration original delivery creation+five minutes. Server dispatch/retry stops
at that TTL. Apple expiration is best effort: it cannot guarantee recall or
prevent late delivery; in-flight and already delivered alerts cannot be revoked.

One postgres cron `kiko-push-dispatch` runs `private.push_tick()` each minute,
retaining existing pg_cron/pg_net versions and AI/deletion cron. Minute housekeeping
is bounded. No due committed work: no random wake generated, no queue outbound.
Due work: one random256bit two-minute one-use capability, hash only stored in
push_wakes; fixed project push-worker HTTPS URL. Queue body contains only that
capability, no stable key or account/target/content. **Never inspect/print queue
bodies or wake/device/capability/hash/signing-key columns.**

Every actual send reattests SQL source/currentbinding/session immediately before
provider call. A concurrent revoke/block/read/delete after this check can race
provider acceptance; generic payload limits disclosure. Pending deletion gates
registration, trigger eligibility, manifest and resolve before physical cascade.
Foreground social refresh is unchanged. Resolve requires unread source too.

## Retention and erasure

Nine private RLS relations: settings; token fences; session fences; registration
challenges; devices; events; deliveries; batches; wakes. No app/service direct
DML/policies. Postgres owns tables/sequence/helpers; only five RPCs have service
execute. Sequence has no client/service grant. No account-deletion HMAC reuse.

Raw APNs token exists only in device row and server manifest/provider request.
Device session/profile FKs CASCADE. Challenge/session fences auth.sessions FKs
CASCADE; challenge/profile, event actor/recipient profiles and both actual source
FKs CASCADE. Device deletion cascades exact version pending deliveries. Source
row deletion cascades events/deliveries. Batches remain independent until finished
or expired and no delivery references them. Token hash/environment replay fence
has no user/rawtoken and remains a private technical replay fact, not a legal or
anonymity guarantee. Account/Auth deletion must remain the existing real gate.

Challenge expiry2minutes; receipts48h; devices30days; events7days; deliveries5min;
batch lease120s; wakes2minutes. Eligibility enforces expiry immediately; physical
GC may lag under backlog. Tick deletes<=1000 rows **per class**; deliveries first,
then expired childless event/device/batch parents, expired receipts/wakes. Parent
GC skips remaining children, avoiding unbounded FK cleanup in tick. Actual
account/source deletion and binding replacement still use required cascades.
No cleanup in ordinary registration/dispatch other than necessary exact binding
replacement/detach/suppression. Token fences intentionally do not age out.

## Safe reviewed readback (root only)

Read metadata/counts, never raw token/capability/hash/secret values:

- Exact seven old migration/old Edge identities; expected new source hashes.
- Table names/owners/RLS enabled, zero policies, table/sequence/function ACLs,
  helper empty search_path and five service-only signatures.
- `select enabled,topic from private.push_settings` (false/com.kiko.app).
- Counts only for nine push tables and due deliveries; enabledfalse implies no
  generated event/send, not a false registration success.
- FK definitions covering sessions/profiles/sources/device versions/batch anchor.
- Named cron job username postgres, command private.push_tick, minute schedule;
  preserve prior cron/extensions. Do not invoke valid tick/wake for acceptance.
- Observe natural empty cron via metadata/counts only, no queue body inspection.
- `scripts/probe_push.mjs` is UNEXECUTED anonymous-denial source. It checks method,
  missing key/session before malformed/owner body, malformed detach/worker,
  deliberate known-bogus wake, and all five RPC permission42501. It never creates
  a real registration or invokes a valid capability/tick. It expects explicitly
  supplied **public** URL/key only; never pass service keys.

## Remaining acceptance

The regression sources are unexecuted. An isolated, preprovisioned disposable
harness is required for session/token sequence races, lock contention<=750ms,
lease replay/recovery and cascade behavior; do not invent fixtures on production.
Review SQL and PL/pgSQL AST separately from actual PostgreSQL semantics. Positive
provider/HTTP2/physical-device permission, signing, notification delivery and tap
navigation acceptance are still unverified. No automatic production enablement.

References verified during implementation:
[Supabase configuration](https://supabase.com/docs/guides/functions/function-configuration),
[pg_net](https://supabase.com/docs/guides/database/extensions/pg_net),
[Deno HTTP client options](https://docs.deno.com/api/deno/~/Deno.CreateHttpClientOptions),
[Apple requests](https://developer.apple.com/documentation/usernotifications/sending-notification-requests-to-apns.md).
