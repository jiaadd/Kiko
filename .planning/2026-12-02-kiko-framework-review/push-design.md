# Kiko Module8 — background social notifications

2026-12-03 · root `/Users/shangbao666/Desktop/Project/Kiko` · English UIKit/Swift5/iOS16/com.kiko.app.

## Intent and authorization

Complete the existing Settings Notifications entry and background message/follow/like/comment alerts, with honest permission/setup state and safe navigation into actual data. User authorized module-by-module development and automatic continuation; routine implementation choices below are root proposals, not invented user agreement. No new product question is required. No permission prompt automatically on launch. Current foreground Realtime refresh remains.

Options considered: native APNs using existing Edge/DB; a third-party push provider (extra SDK/account/data processor); foreground-only Realtime (does not complete background alerts). Choose native APNs with server-only credentials and no new SDK. Cost: Apple configuration and physical-device acceptance remain required; hosted HTTP/2 support must be positively accepted later.

## Existing seams and scope

AppDelegate currently starts WalletRuntime only. SceneDelegate builds a single AppCoordinator and reports foreground. AccountStore publishes actual signedIn/Profile, signedOut/restoring/unavailable/deletionRecovery (root also handles password recovery separately) and fences authorized work. CommunityTabBarController owns five original-style tabs, SocialRouter and Settings. Settings currently has a direct system-settings row; do not implement the prototype switch as a fake permission state. Replace with truthful permission page matching existing Form/PrototypeUI. SocialRouter can open profile/video and server-attested conversations (including Module7 readonly); retain its existing access rules. Do not force-pop/dismiss draft/picker/call/recovery. App runs single scene.

Server uses real Auth getUser/session_id plus DB auth.sessions existence, private helpers and service-only RPCs. public.social_messages/social_notifications already have controlled INSERTs and visibility/unread helpers. Account deletion pending closes private.social_available; profile/Auth cascades actual ownership. Six prior and Module7 migration bodies immutable. No push tokens/outbox/entitlement exist today.

## Constraints and acceptance boundary

- Keep UIKit, Swift5, iOS16, Bundle ID com.kiko.app and current project generator, REST ephemeral transport, English UI. No SDK/language/minOS upgrade.
- No phone business disk cache, installation ID/counter or new Keychain item; APNs token/challenge/detach capability/event intent in process memory only. Existing login Keychain remains.
- No builds/typechecks/test-body execution (Swift/JS/SQL), native/simulator/provider/Apple/model/mail/fixtures/actual deletion/moderation/purchase/valid worker wake. Syntax/AST/project/source inspection allowed. Root alone may deploy reviewed DDL/Edge and perform anonymous denials/readbacks/natural empty cron. Missing external configuration never becomes fake success.
- Unborn codex/foundation-auth; filesystem snapshots, no commit/push/merge/worktree cleanup. Do not read Downloads/app-38404916.txt or any secret value. Worker/implementer never cloud-mutates.
- No private chat text/actor/user/target in lockscreen payload or log. No call notifications: calls remain UI-only. APNs accepting a request is not device delivery; offline logout/in-flight/already-delivered Apple notifications cannot be recalled.

## Native permission and registration

New Notifications page reads UNUserNotificationCenter.getNotificationSettings on appearance/foreground, shows actual authorization and setup state. Explicit Enable requests alert+sound+badge only when notDetermined; denied/authorized has Open Settings. Preserve the original Settings Notifications row/switch appearance as a read-only actual-OS permission indicator (not an independent app toggle); tapping the row opens the permission page. No fake UISwitch or second in-app toggle that foreground silently reenables. Missing backend setup: plain English 'Notifications are currently unavailable. Please try again later.' Permission and backend status are separate. No secret/provider setup details in product.

AppDelegate installs center delegate and APNs success/error callbacks. RegisterForRemoteNotifications each launch/foreground with already-authorized/provisional/ephemeral permission, never prompt automatically. Variable-length Data→lowercase hex, bounded1…1024bytes (not fixed32). Registration failure gives retryable state without a fabricated token. On cold launch with denied permission and no memory detach capability, own status provides the current version; after identity/generation checks use authenticated unregister for that exact version. Late unregister cannot unlink a replacement. Only prepare/register require enabled provider; status/unregister/resolve remain available under actual live Auth when provider is disabled.

Process PushRuntime holds latest token and monotonically changing local token epoch (memory only), actual scene coordinator bridge and at most one tap event UUID. Account-bound PushRegistration owns generation plus signed-in user; attach/detach follows real root state. State leaving signedIn immediately cancels/stops work, scrubs event/binding and best-effort detaches last actual binding; old async results cannot attach/route under another identity. Foreground reconcile rereads permission and actual Auth. No application token/capability logging.

### Two-phase actual-session binding (required)

Auth.created_at ordering is explicitly rejected: nullable/ORM timestamps and distributed Auth clocks do not establish DB sequence. Prepare issues a server DB-monotonic sequence but NEVER mutates binding or invalidates any other challenge. Native after prepare awaits rechecks actual registration generation+user+token epoch before sending register. Register atomically compares issued sequence against BOTH token+environment fence and actual Auth session+environment fence. Only successful register advances fences. Thus older register arriving after newer bound sequence fails; an old prepare arriving late cannot bind by itself. Same consumed attempt succeeds only while its exact version is still current; cannot resurrect detached/replaced binding.

Request UUID and random256bit detach capability are immutable per registration attempt, memory only. Generate capability with SecRandomCopyBytes, fail closed. Server hashes capability. Challenge is owner+actualsession+token/env+request bound, expires2min; consumed idempotency authorization window48h; bounded physical GC may lag under backlog. One device per actualsession+environment and per token+environment; different sessions permit different devices. Token rotation replaces old current binding; update version UUID, cascade old pending deliveries. Default live device expiry30days, renewed only by valid handshake.

Opaque APNs token plus real Auth is standard trust, not device attestation. An attacker intentionally holding a victim raw token and live credentials is outside the benign delayed-request guarantee; revoked actual sessions still cannot register.

## Frozen user contract

`POST /functions/v1/push` with public apikey+real Auth Bearer, Auth-before-bounded-body4KiB; no owner/session selector. Real session and pending-availability checked again in SQL. No-store JSON.

- `{action:'status',environment:'sandbox'|'production'}` → `{configured:Bool,registered:Bool,registration_id:UUID|null}` for actual session AND requested current build environment. configured requires SQL enabled AND correctly shaped present provider settings in Edge; never returns credentials/token. Defaultfalse. Registered actual unexpired session+environment binding only; registration_id is its exact version, otherwise null.
- `{action:'prepare',request_id:UUID,token:even lowercase hex2…2048chars,environment:'sandbox'|'production'}` → `{challenge_id:UUID,expires_at:String}`. Disabled/missing-config503; request_id fingerprint collision409. Repeat exact unexpired attempt returns same challenge; expired unconsumed attempt requires a new requestUUID.
- `{action:'register',request_id:UUID,challenge_id:UUID,token:samehex,environment:same,detach_token:64lowercasehex}` → `{registration_id:UUID}` current exact binding version. Disabled/missing config503; stale/expired/replaced challenge409. No public raw token echo. Duplicate exact current attempt returns same version.
- `{action:'unregister',registration_id:UUID}` → `{unregistered:true}`: actual user+session+exact bindingversion only; absent/replaced is same success, never unlinks a newer version. Allowed with missing/disabled provider because it only removes an actual own binding.
- `{action:'resolve',event_id:UUID}` → `{kind:'conversation'|'profile'|'video',target_id:UUID}` only for actual recipient, unexpired event and currently permitted source; otherwise404/unavailable. No message/body/profile fields returned.

Generic user failures:405/method_not_allowed,401/invalid_api_key or invalid_session,400/invalid_request,404/unavailable,409/registration_conflict,503/push_unavailable. English curated messages, no upstream internals.

`POST /functions/v1/push-detach` is a SEPARATE capability-only endpoint: exactly `{detach_token:64lowercasehex}`,<=256byte JSON,5s. No apikey/Auth/target/path selector required. Malformed400; unknown/alreadydetached returns200 `{detached:true}` to avoid oracle; exact hash/version match removes only that binding. It cannot authorize sends/read/user selection or unlink replacement binding. Use random current capability after local logout has already cleared credentials; best effort, not a guaranteed offline revoke. Hash-only database and no body logs.

## Database design

Nine private closed RLS tables, no client/service direct DML. Owner postgres, search_path='', explicit REVOKE on all recreated helpers, only public service RPC entrypoints:

1. push_settings singleton enabledfalse, topic fixed com.kiko.app; no provider key.
2. push_token_fences token_hash/environment, last_bound_seq; no raw token/owner. Private technical replay fact retained without anonymity/legal promise.
3. push_session_fences actual auth.sessionsFK CASCADE/environment/last_bound_seq, actual userFK if needed.
4. push_registration_challenges requestUUID, randomchallengeUUID, DB sequence, actualsession+userFK CASCADE, fingerprint/hash fields, expiry/consumedversion/detach hash only. GC<=48h.
5. push_devices rawtoken only for provider, tokenhash/env/session/userFK CASCADE, versionUUID/hashedcapability/last_seen/expires_at; unique token+env and session+env. Deleting binding cascades deliveries. Pending account excluded before physical cascade.
6. push_events opaqueUUID, source_messageFK OR source_notificationFK CASCADE, actor+recipientprofileFK CASCADE, created/expires7days. No raw text/avatar/path/snapshot. One event per actualsource/recipient.
7. push_deliveries event/device/version, expires5minutes, due/attempt/lease; dedupe(event,deviceversion). No text; worker result codes curated.
8. push_batches opaqueUUID/leaseUUID/lease120s; independent anchor retained until finish/expiry even if deliveries cascade.
9. push_wakes hash/expiry2minutes, one use. No stable wake secret.

Sequence/fences and challenge validation lock in deterministic order under750ms lock_timeout, retry failclosed on deadlock/serialization, no global deadlock-free claim. Do not block social transaction on external network. Trigger SQL only. Finite GC for events/challenges/devices/wakes/batches via minute tick, bounded batches; no unbounded ordinary transaction cleanup.

`public.push_action(p_user_id uuid,p_session_id uuid,p_action text,p_payload jsonb default '{}') → jsonb`, `push_detach(p_token text)→jsonb`, `push_claim(p_token text)→jsonb`, `push_step(p_batch_id uuid,p_lease_token uuid,p_action text,p_payload jsonb default '{}')→jsonb`, `push_configure(p_enabled boolean)→jsonb`: service_role EXECUTE only; private helpers no app/service grants. Topic immutable. Configure is trusted setup only, never app action. Native consumes only user contracts; worker and RPC internal manifest may be fully detailed by backend builder and consumed only within that task.

## Events and dispatch

Controlled social_messages and social_notifications AFTER INSERT create events+deliveries only if settingsenabled and currently eligible devices exist; no fake events while defaultdisabled. Message recipient derives actual other conversation participant. Self/pending/banned/blocked/invisible sources skipped. Follow/like/comment reuse private.social_notification_visible; message unread compares private.social_reads tuple. One source transaction duplicate remains one event.

Unique postgres minute cron kiko-push-dispatch→private.push_tick, preserve existing AI/deletion cron/extensions/7 migrations/otherEdge versions. No due work=no wake/no outbound; housekeeping still bounded. Due committed delivery creates short one-use random capability in fixed project HTTPS push-worker URL, no key/user/target in net queue. Do not select queue body/capability. Readbacks count only.

push-worker accepts only `{token:64lowercasehex}`<=256bytes/5s, wrong method405, malformed/unknown/replay403/invalid_wake. At most100deliveries/batch,120slease, total50s including reads/network, max4 concurrent requests, call<=10s/remaining deadline. Claim consumes valid wake then attests batch. Every send obtains current SQL manifest/recheck of actual Auth session/user availability, pending, block/source visibility/unread, bindingversion/expiry. No user-selectable path/provider URL. Remaining race between DB check and provider acceptance is documented; generic payload limits privacy.

Payload: `{aps:{alert:{title:'Kiko',body:'You have a new notification.'},sound:'default'},event_id:UUID}` only. No badge number without authoritative count; no content-available/background mode or RTC/VoIP. APNs fixed https://api.sandbox.push.apple.com or https://api.push.apple.com with actualtoken, topiccom.kiko.app, apns-push-typealert, priority10, expiration original5minuteTTL, collapseID eventUUID. Accepted200 records accepted, not delivered. Source may remain routable7days.

ProviderJWT ES256 iss=APNS_TEAM_ID/iat; APNS_KEY_ID and PKCS8 APNS_PRIVATE_KEY only Supabase Secrets; validate shape, never print. CacheJWT at most50min and use HTTP/2-only Deno.createHttpClient({http1:false,http2:true}); close client appropriately. Unsupported host/HTTP2/missingkey failclosed curated503, no pretend HTTP1 fallback. Actual Edge+Apple transport acceptance later. No provider operation this delivery.

410 or400 BadDeviceToken/DeviceTokenNotForTopic invalidates only matching exact bindingversion;410timestamp must not invalidate newer registration. 429/5xx/transport deadline boundedretry untiloriginal5minuteTTL; permanent payload/config/providerauth errors record curated result and do not delete unrelated/valid token. Missing/disabled provider leaves pending bounded work for future retry, never accepted. Step reports use attested delivery IDs/currentlease only, reject arbitrary status/owner/token fields; lease expiry recovers. Provider results never become a fake financial/social mutation.

## Tap navigation

Center delegate passes only validated UUID event_id, in memory, no network in callback; completionHandler always called. Foreground presentation suppressed unless root currently authenticated; any banner remains generic and actual foreground Realtime refresh continues.

SceneDelegate also forwards connectionOptions.notificationResponse at actual cold scene creation. A tap may wait through initial restore or first login at process coldstart; keep at most one intent, expires in-memory after60s. Clear intent on explicit logout/account identity replacement/deletion/password recovery. After actualsignedIn, resolve via actualauthorized; old identity/generation result cannot route. If current root has a modal/picker/call/recovery or is inactive, do not force-dismiss or schedule an unexpected late redirect: clear intent and show neutral 'Open News to view your notifications.' only when safe. Otherwise push on selected existing navigation controller preserving underlying draft/stack. Source unavailable yields 'This notification is no longer available.' No route mutation using untrusted payload target.

Resolved conversation loads social.messages(target_id,cursor:nil).conversation through actualservice then existing showChat guard; profile/video use existing routers and re-fetch authorization. No forced tab switch/pop/replayed repeated intent; same tapUUID deduped only for in-flight resolution then discarded, no persistent history.

## Configuration and deletion integration

Kiko.entitlements aps-environment=$(KIKO_PUSH_ENVIRONMENT); Debug development/Release production; Info KikoPushEnvironment uses same build setting, mapsdevelopment→sandbox. Set CODE_SIGN_ENTITLEMENTS using deterministic Ruby generator; preserve existing explicit signing style/team/profile fields (Automatic default when none), treat blank Team as unset, never fabricate a Team or silent backgroundmode. Real Apple capability/profile/key provisioning later. New schema FKs remove device/session/event raw data with account deletion; token technical hash fence remains private, never reuse account-deletion HMAC secret. No token storage activates without erasure gate.

## Required source coverage and evidence

Unexecuted native continuation tests: old prepare completes after newer account bound→zero old register; sameidentitytokenrotation oldcompletion fenced; deniedpermission detaches (cold process uses version-bound authenticated unregister); malformed token/no backend configured not success; logout/newaccount/late resolve cannot navigate; coldtap waitsactualAuth and blockedmodal no forcedpop; actualSettings usespermissionpage.

Unexecuted backend behavior tests: Auth-beforebody/noownerselection; newerchallengebindfirst→olderregisterdenied and olddetachcannotunlink; session/tokenfences+samecurrentretry/replacedretry; actual pending/deleted/blocked/read source suppresses sends+resolve; lease/replay/partialbatch/cascadeanchors; 410exactversion/timestamp; provider429/500/deadline bounded/no privatepayload; no duecron/nooutbound. SQL regressions use separately provisioned isolated harness only, no fixtures/provider/test bodies today.

Root later may deploy only reviewed migration and three newEdge functions, inspect exactSQL/source/ACL/RLS/configfalse/FKs/cron/7oldmigrations+9oldEdge identities, runanonymousdenials only, observe naturalemptycron and allcounts0. No real token/authchallenge/provider request/wake. Keep advisor links and source manifest; actual permission/signing/HTTP2/APNsdelivery/navigation/concurrency positiveacceptance remains unverified.
