# Account deletion API — Module7 contract

Source reviewed and backend deployed 2026-12-03. Migration `20261203082036_account_deletion.sql`, account v5 and account-deletion/account-deletion-worker v1 are ACTIVE with exact source readbacks. Thirteen anonymous denial/schema-exposure checks met expectations; no real deletion, valid worker wake or positive Auth/Storage/Apple/native acceptance executed. Native consumes only the user receipt and inherited DTO additions below. Deployment evidence and limits are in [Module7 delivery](/Users/shangbao666/Desktop/Project/Kiko/docs/第七模块-账号删除.md).

Runtime update 2026-12-03: the previous cold-invalid-refresh notice gap has been fixed and covered through real Store/Coordinator tests. An isolated native QA completed exact DELETE + destructive confirmation; the actual minute worker purged Auth/profile/session/wallet/check-in and its own sent message while preserving the peer's own message and supported read-only history. See runtime acceptance receipt. Job remains `purged`, not `finished`, during the conservative three-hour late-upload margin. Earlier source-only/anonymous checks remain historical evidence, not current positive acceptance.

## User endpoint

`POST /functions/v1/account-deletion`, public `apikey`, real Auth Bearer. No SDK import. Method/key/Auth getUser signature validation, nonanonymous authenticated subject, token expiry, session UUID binding and database session existence/expiry precede bounded JSON body reading (4 KiB, bounded deadline). Own pending identity can recover receipts until physical Auth deletion. Response is `Cache-Control: no-store`.

| Request | Response |
| --- | --- |
| `{ "action":"status" }` | `{ "status":"none" }` or active receipt |
| `{ "action":"request", "request_id":"UUID", "confirmation":"DELETE" }` | canonical active receipt |

Receipt: `{status:"accepted"|"processing",request_id:UUID,requested_at:String}`. UUID and requested_at are canonical server values. Existing own request wins over a new device UUID. A UUID already belonging to another account conflicts when no own active request exists. Unknown fields, including owner/target/worker/operator, reject. Request transaction only records authorization and closes app availability; it does not delete. Accepted requests cannot be cancelled. `accepted`/`processing` never mean files are fully erased. The client retains one in-memory attempt UUID across uncertain retries; no business disk cache.

| Code | HTTP | Message |
| --- | --- | --- |
| method_not_allowed |405|Use POST.|
| invalid_api_key |401|Invalid API key.|
| invalid_session |401|Please log in again.|
| invalid_request |400|Check the request fields.|
| operation_conflict |409|This request could not be accepted. Please try again.|
| deletion_unavailable |503|Account deletion is temporarily unavailable. Please try again.|

Successful password login checks the actual proven Auth user using the service-only pending helper. Pending login revokes the newly issued local session and returns HTTP410 `{code:"deletion_pending",message:"Account deletion has been requested. This account is unavailable."}` without tokens. Lookup failure also attempts revocation and returns curated503. Revocation transport failure never returns the session; the database gate stays closed. Registration and unsuccessful credential handling retain prior behavior.

## Inherited contracts

`social_action` retains its endpoint/actions and original body through a closed private legacy function. Only a physically NULL participant plus the surviving actual live member exposes `read_only:true,peer:null,available:false,unread_count:0`. Its preview/messages contain solely the survivor's own messages/images and `read_by_peer:false`. Existing `(timestamp,id)` descending pagination with limit1…20 is preserved. Normal responses carry `read_only:false`; older omitted field decodes false. Present blocked/banned/pending peers stay inaccessible. Sends, image preparation, read mutations and peer actions cannot mutate a retained conversation. Both-NULL now-empty affected conversations alone are removed during purge. No synthetic profile is introduced. Explicit surviving-member message hints support open-screen refresh.

Server-verified commerce settlement may return `{transaction_id:String,finish_transaction:true,outcome:"account_deleted"}` without `wallet`, only for exact erased-order HMAC and product match. It never credits or refunds. Authenticated client verification and unchanged signed Apple notification proof remain required. Signed-out device StoreKit transactions wait for a later live login, including a new account; server notifications do not finish a device queue. No new financial route.

## Closed service RPCs

Public schema RPC signatures exist for PostgREST, EXECUTE only service_role; new private tables/helpers have no client/service direct grants. All user/session IDs below are server derived.

- `account_deletion_action(p_user_id uuid,p_session_id uuid,p_action text,p_payload jsonb default '{}') → jsonb`: user requests/status above. Live Auth/session check independent of social availability.
- `account_deletion_pending(p_user_id uuid) → boolean`: only proven password-login Auth user; no public action exposes it.
- `account_deletion_claim(p_token text) → jsonb`: consumes one hashed two-minute wake, then locks at most one due account job or <=100 due media rows with SKIP LOCKED. Oldest next_attempt across account/media classes prevents starvation. Returns `{kind:"empty"}` or `{kind:"account"|"media",request_id:UUID,lease_token:UUID}`. Media request_id is opaque batch UUID, never a user ID. Lease120s, account attempts increment. Invalid/reused/expired token raises `invalid_wake` before work access; claim cannot authorize new requests.
- `account_deletion_step(p_request_id uuid,p_lease_token uuid,p_action text,p_payload jsonb default '{}') → jsonb`: payload must be exactly `{}`; lease must match and remain live. Unknown action/fields reject. Account steps lock the job; media steps keep all batch anchors until finish, even when objects disappear. SQL job locking and purge lock waits are capped750ms. No caller paths/owners accepted.

| Step | Result and authority |
| --- | --- |
| manifest | `{objects:[{bucket_id:String,name:String}],phase:"requested"|"purged"}`, <=100 exact metadata paths, user prefix in Kiko buckets OR actual owner/owner_id in any bucket |
| purge | `{phase:"purged"}` after independent metadata/config recheck and atomic audit/order erasure/Auth cascade, or `{retry:true}`; busy/deadlock/serialization rolls entire erasure subtransaction back, retains job and releases lease for retry |
| finish | `{finished:true}` only purged, safety margin elapsed, empty authoritative metadata and durable retirement key exists; scrubs owner/lease/error, otherwise `{retry:true}` and releases lease |
| retry | `{retry:true}`, fixed code only, release lease, next minute |
| media_manifest | `{objects:[{bucket_id,name}]}`, only current exact objectID/bucket/name and matching retired owner/prefix, <=100 |
| media_finish | `{checked:true}`; delete queue rows only when authoritative metadata absent/no longer matches, release/retry remainder next minute |
| media_retry | `{retry:true}` release batch/lease and defer next minute |

Internal fixed errors include `invalid_lease`, `invalid_wake`, `invalid_request`, `storage_configuration`, `storage_changed`; upstream/private details never cross endpoints. Failure leaves durable work/lease expiry; capability endpoint does not expose these internals.

## Worker endpoint and erasure lifecycle

`POST /functions/v1/account-deletion-worker` accepts only `{token:64lowercasehex}` (256 byte JSON limit,5s read bound), no public target/action/path. Wrong method405; malformed/unknown/replayed wake403 `invalid_wake`. It consumes one claim and works within50s including body/network time; each upstream call <=10s and remaining deadline. Response counts only `{processed:0|1,attempted:Number}` (attempted paths, not an erasure-completion assertion). No raw tokens/leases/paths/users logged/returned. A failure gives curated503; best-effort leased retry within remaining time, otherwise lease expiry recovers.

Storage deletion uses only real Storage `DELETE /storage/v1/object/{bucket}` with exact attested `prefixes`. DELETE reply never proves absence: SQL rechecks current metadata. No SQL object metadata DELETE or Storage triggers. Config guard conservatively pauses all deletion while any bucket is non-STANDARD/versioning enabled or any archived/versioned/delete-marker object or multipart upload exists. Private Kiko buckets must both exist and remain private STANDARD/DISABLED. Conservative global fencing can delay unrelated deletion until unsupported configuration is resolved; it never claims false completion.

Purge physically removes Auth after independent file absence. Auth/profile cascade removes personal data, videos, outgoing messages, wallet, AI and own reports. Other reporters keep their own typed report projection with NULL target references. Affected private review payloads/notes are deleted before cascade; only keyed operation hashes remain, so old review UUID returns `operation_expired`. Normal audit UPDATE/DELETE remains immutable. Erasure context is transaction-local request/lease under postgres-owned security-definer step, valid live job plus preinserted exact operation tombstone; no public context setter. Minimal erased orders keep only keyed order hash and product, no user/transaction/receipt link.

Acceptance stores a private HMAC retirement key. Initial safety_until is requested_at+3h, a working margin, never a bound on direct upload completion. Every minute, keyset sweep reads at most1000 Storage metadata UUIDs, wraps after end, queues matching retired objects by actual object UUID (deduped), and worker claims <=100 per media batch. This continues after finished job owner scrub and7day job expiry. Arbitrarily late uploads behind cursor are discovered on later wraps. HMAC key32bytes is generated inside migration, never sent to Edge/native/net/artifacts. Technical hashes are private, not a legal anonymity/compliance promise. No full file-cleanup deadline during provider failures. Future APNs token storage must join erasure before activation.
