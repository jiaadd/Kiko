# Push API — Module8 (wire v3)

Reviewed source and default-disabled backend deployed on2026-12-03. Anonymous denial/catalog evidence is in push-deployment.json and push-boundary-probes.json; no positive native/provider acceptance is claimed. All JSON responses use
`Cache-Control: no-store`. Product text remains English. No caller selects an owner
or Auth session; Edge verifies public API key, actual Auth `/user`, JWT session and
SQL actual-session/availability **before reading any body**, then SQL rechecks.

## User endpoint

`POST /functions/v1/push`, public `apikey` and real authenticated Bearer. JSON <=4096
bytes, total Edge budget15s, each upstream call<=10s. Exact fields only:

| Request | Response |
| --- | --- |
| `{action:"status",environment:"sandbox"}` | `{configured:boolean,registered:boolean,registration_id:UUID\|null}` |
| `{action:"prepare",request_id:UUID,token:hex,environment:"sandbox"}` | `{challenge_id:UUID,expires_at:ISO timestamp}` |
| `{action:"register",request_id:UUID,challenge_id:UUID,token:hex,environment:"sandbox",detach_token:hex64}` | `{registration_id:UUID}` |
| `{action:"unregister",registration_id:UUID}` | `{unregistered:true}` |
| `{action:"resolve",event_id:UUID}` | `{kind:"conversation"\|"profile"\|"video",target_id:UUID}` |

Environment is required on status/prepare/register: `sandbox` or `production`.
Status reports only that environment's actual session binding. Internal prebody
session preflight uses sandbox status and discards its binding projection; after
parsing, requested status is read again. Configured is SQL enabled AND shaped
present Edge APNs settings AND HTTP/2 client API availability. It does not attest
Apple credentials or delivery. Status/unregister/resolve work with provider absent
or SQL disabled. Token is lowercase even hexadecimal2…2048 characters, not fixed32
bytes. Detach token is random256bit,64 lowercase hex, immutable per attempt.

Prepare never alters a current binding. Same exact unexpired unconsumed request
returns the same challenge; conflicting fingerprint or expired attempt409, use a
new request UUID. Two-minute challenge is actual owner/session/token/environment
bound, assigned DB sequence. Register compares both token/environment and actual
session/environment sequences, advances both only on success. A consumed retry
returns its exact version only while that binding remains current and unexpired;
after detach/replacement it409. Current retries do not extend expiry. Successful
new handshake renews the30day expiry. Receipts last at most48h plus bounded GC
backlog; token fences remain private technical replay facts without owner/rawtoken.

Unregister removes only the exact actual user/session/version, independent of
provider state. An absent/stale/foreign version returns the same success. Cold
permission denial can read current environment status then unregister its version;
a delayed request cannot remove a replacement. Separate capability detach supports
logout after local credentials have already cleared. Native must also fence its
own generation/user/token epoch before register/unregister/resolve completion.

Resolve checks recipient, seven-day event TTL, actual source existence, both
profiles, blocks, current visibility and unread state. It returns no content or
actor data. Deleted/blocked/read/unavailable/expired sources404. Push payload
supplies only event UUID; it cannot select a navigation target.

## Capability detach

`POST /functions/v1/push-detach`, exactly `{detach_token:hex64}`, JSON<=256bytes,
5s total. No apikey/Bearer required. Valid unknown/alreadydetached returns
`{detached:true}`; malformed400. Hash matches only its immutable binding. Offline
logout cannot guarantee revocation of already queued/in-flight Apple requests.

## Failures

Curated `{code,message}`:405 `method_not_allowed`;401 `invalid_api_key` /
`invalid_session`;400 `invalid_request`;404 `unavailable`;409
`registration_conflict`;503 `push_unavailable`. No upstream bodies/credentials
or token echoes. Body overflow/malformed content is parsed only after user Auth.

## Internal service RPC and worker contract

All five public RPCs are **service_role EXECUTE only**; nine private closed RLS
relations and helpers deny all client/service direct access. SQL owner postgres,
empty search_path. Public RPC signatures:

- `push_action(p_user_id uuid,p_session_id uuid,p_action text,p_payload jsonb)`.
- `push_detach(p_token text)`.
- `push_claim(p_token text)`.
- `push_step(p_batch_id uuid,p_lease_token uuid,p_action text,p_payload jsonb)`.
- `push_configure(p_enabled boolean)` returns `{enabled,topic:"com.kiko.app"}`.

`POST /functions/v1/push-worker` accepts exactly `{token:hex64}`,<=256bytes/5s
body, no API key/user identity. Wrong method405; malformed/unknown/expired/replay403
`invalid_wake`. Claim consumes a hash-only two-minute wake before provider creation.
Valid disabled claim returns null. Otherwise claim returns
`{batch_id:UUID,lease_token:UUID,delivery_ids:UUID[]}`, at most100 IDs,120second
lease. Batch anchor has no FK to a delivery/device/event; partial cascades cannot
remove the batch. Claim uses `FOR UPDATE SKIP LOCKED` and expired leases recover.

Each manifest step: `action:"manifest",payload:{delivery_id:UUID}`. SQL checks
batch/lease then current exact version, real session, account availability,
source visibility/block/unread/expiry and SQL enabled. Invalidated/cascaded work
returns null (suppression marks a surviving row); valid manifest returns
`{delivery_id,event_id,version,token,environment,expires_at}` **only to worker**.
No user/actor/target/text/snapshot crosses this boundary.

Result step: `action:"result",payload:{delivery_id,outcome,invalidated_at?}`.
Allowlisted outcomes: `accepted`, `retry`, `permanent`, `invalid_token`,
`unregistered`. Only unregistered takes positive numeric APNs epoch milliseconds
`invalidated_at`. Unknown fields/outcomes reject400. Attested ID/current lease
required; cascaded row returns null. Retry exponential10…60s until original TTL,
never extends original five-minute deadline. Accepted means Apple HTTP200,
**not device delivery**. Invalid token deletes only exact id/version;410 also
requires registration timestamp<=Apple invalidation timestamp. Other errors never
delete valid tokens. Finish with `{}` releases surviving pending work to retry
>=30s and marks the independent anchor finished. Finish after lease expiry403.

Worker total50s including reads,<=4 concurrent calls, each provider call<=10s and
remaining total/original expiry. Missing provider leaves retry work pending; no
accepted result is fabricated. Deadline/DB failure can leave lease until expiry;
acceptance before failed result persistence can cause duplicate generic alerts.
