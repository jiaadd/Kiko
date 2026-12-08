# Community / media API (videos and photo posts)

Project scope: `/Users/shangbao666/Desktop/Project/Kiko`, company project `dmbxaalmrqnypjprlwbx`. Deployment records: `community-deployment.json`; runtime acceptance is separate. Account function and owner-only profiles policy are preserved.

## Transport and authority

`POST /functions/v1/community`, JSON ≤32 KiB, `apikey: <configured publishable key>` and `Authorization: Bearer <real user access token>`. `verify_jwt=false` enables modern API keys at the gateway; the function **always** verifies ordinary callers with Auth `/auth/v1/user`, checks matching JWT `sub`/`session_id`/expiry, and the SQL RPC checks current `auth.users` + live `auth.sessions` (including not_after and ban). Auth errors prefer symbolic `error_code`, tolerate numeric `code`. Modern plural key environment JSON `.default`, legacy env names containing modern keys, and legacy JWT keys follow account module's resolver.

All new tables have RLS and no anon/authenticated grants. All writes, reads, paths, moderation and financial data go through service-only `community_action(uuid,uuid,text,jsonb)`; `p_user_id`/`p_session_id` are supplied by Edge only. Clients cannot choose an actor or execute this RPC. Unknown body fields are rejected, including server-only `_media_validated`, status, price and moderation attributes. Keys occur on upstream `apikey` only; user bearer is sent only to Auth. No request/token/signed URL logging. No public view exposes profile email. Author projection is id/display_name/avatar_url only.

Errors are safe English `{code,message}`: 400 invalid_input/invalid_action/invalid_request/invalid_media/upload_incomplete, 401 invalid_api_key/invalid_session, 402 insufficient_balance, 403 forbidden/account_disabled, 404 video_unavailable, 409 upload_conflict, 429 rate_limited, 503 upstream unavailable. SQL diagnostics never pass through. Media signing failure returns null URL rather than leaking diagnostics.

## DTOs

- Cursor: `{timestamp: ISO8601, id: UUID}`; absent/null starts a page, `limit` 1..20 (default20). Pages return `{items:[],next_cursor:Cursor|null}`.
- Destination: `{id,country_code,country_name,city_name:null|string,label}`.
- Author: `{id,display_name,avatar_url:null|string}`.
- Available Post (the existing response key remains `video`): `{id,available:true,media_type:"video"|"image",image_urls:[string|null],caption,author,destination:null|Destination,status,created_at,published_at:null|string,like_count,comment_count,is_liked,is_saved,is_following,is_owner,cover_url:null|string,video_url:null|string,duration_seconds}`. Video posts have `image_urls:[]` and their existing duration. Image posts have ordered `image_urls`, first image as `cover_url`, `video_url:null`, and numeric `duration_seconds:0` for existing decoder compatibility. This zero is a projection value; image rows have no video path, video bytes or duration. Optional `rejection_reason` is own safe public reason; others get null. Raw paths/internal manifest never leave Edge.
- Unavailable Saved entry: exactly `{id,available:false}`. No caption/author/path/URL/count/status leaks. Saved relations are private to their owner.
- Comment: `{id,video_id,author,body,created_at,is_owner}`.
- Wallet: `{available,reserved,claimed_today,next_day,next_reward,reward?:Int}`. No welcome balance. No IAP credit endpoint is introduced.
- VideoUploadPreparation: `{id,video_upload:UploadTarget|null,cover_upload:UploadTarget|null,video_uploaded:Boolean,cover_uploaded:Boolean}`. Existing response shape is preserved.
- PhotoUploadPreparation: `{id,media_type:"image",image_uploads:[UploadTarget|null],image_uploaded:[Boolean]}`. Both arrays match the immutable request image order, including null entries. In either preparation response, flags are always present; a target is null exactly when that existing file passed server size/MIME/signature validation. Upload only nonnull targets, then submit.
- UploadTarget: `{url,method:"PUT",headers:{"content-type":"video/mp4"|"image/jpeg","x-upsert":"false"}}`. Upload raw bytes using this method/headers. No service key is returned or required for upload.

## Actions

All bodies include `action` and the fields below.

| Action | Fields | Response / behavior |
| --- | --- | --- |
| destinations | none | `{items:[Destination]}` |
| feed | query? ≤100, country_code?, destination_id?, following?, cursor?, limit? | Page; published_at DESC/id DESC, published only, both-way blocks excluded. Caption, destination label and display name search; country/city/following compose. Empty filters clear them. |
| detail | id | `{video}`; published visible or own draft/pending/rejected/failed. Only this read signs video playback; all ready photo projections sign their ordered gallery images. |
| mine | cursor?,limit? | Page ordered created_at/id; own draft/pending/published/rejected/failed, excludes deleted/removed. |
| saved | cursor?,limit? | Page ordered saved_at/video_id; inaccessible items are tombstones. |
| like / save | id,value Boolean | `{video}`; idempotent set. Unsave succeeds even if target now unavailable. |
| follow | author_id,value Boolean | `{following:Boolean}`; self-follow rejected; either-way blocked follow rejected. |
| block | author_id,value Boolean | `{ok:true}`; self-block rejected. Blocking deletes both-direction follow relations; subsequent reads exclude either-way blocks. |
| comments | id,cursor?,limit? | Comment page ordered created_at/id DESC; blocked authors excluded, counts use same rule. |
| create_comment | id,comment_id UUID,body nonblank ≤500 | `{comment}`; UUID retries must have same owner/video/body; deleted-comment retry rejected. Max10/minute/account. |
| delete_comment | comment_id | `{ok:true}`; own comment only, soft delete. |
| report | id,reason,details? ≤1000,report_id UUID | `{ok:true}`; visible non-own video, enum spam/nudity/violence/harassment/misinformation/other. UUID retry must match owner/target/reason/details. Max20/day/account. Status pending, no client status mutation or staff notes. |
| edit_caption | id,caption ≤500 | `{video}`; own nondeleted/nonremoved item, no fee. |
| delete_video | id | `{ok:true}`; own only, soft hide, release pending reservation exactly once, no published refund. Storage API cleanup best effort. |
| wallet / checkin | none | Wallet; checkin atomically credits once per UTC calendar date. |
| prepare_upload (video) | id UUID,caption ≤500,destination_id?,media_type?:"video",duration_seconds 1..60,width/height 1..8192,video_bytes 1..31457280,cover_bytes 1..2097152 | `VideoUploadPreparation`. Omitting media_type preserves existing clients. `images` is rejected. Same draft/manifest idempotent; already uploaded files are verified and returned with true flags/null targets, only missing files receive signed targets; changed manifest, nonowner collision or finalized id rejected. Max3 open drafts/pending,10 preparations per rolling24h/account shared across both media kinds. |
| prepare_upload (photos) | id UUID,caption ≤500,destination_id?,media_type:"image",images:[{bytes,width,height}] | `PhotoUploadPreparation`. 1–9 ordered JPEGs, each bytes integer1..8388608, width/height integer1..8192. No image object accepts other fields. Video duration, top-level dimensions/video_bytes/cover_bytes are rejected. Same upload UUID binds owner, type, order, sizes, dimensions, caption and optional destination; changing kind or manifest conflicts. Caption may be empty; destination absent/null/empty means none. |
| submit | id | `{video,wallet}`; server verifies files, atomically reserves10 and returns real pending. Repeating pending/published returns existing state with no second charge. |

## Storage and validation

Private bucket `kiko-videos`, 30MiB bucket limit, MIME allowlist video/mp4,image/jpeg; no client Storage policies are added. Video paths are deterministic `{user}/{post}/video.mp4` and `cover.jpg`. Real JPEG photo paths are `{user}/{post}/image-1.jpg` through `image-9.jpg`; the first photo is also the cover and no MP4 is created. Paths are never accepted from request. Preparation HEADs deterministic objects: existing objects must pass exact manifest size/MIME and basic signature validation before being marked uploaded. HTTP404 proves missing; hosted Storage HTTP400 is treated as missing only when the same object's bounded authenticated info response has the exact NoSuchKey/404/not_found envelope. Other upstream failures do not authorize replacement. If an existing retained token completes between HEAD and signing, failed signer response triggers the same object validation before returning uploaded. The API authorizes signed uploads with `x-upsert:false`; existing/finalized objects cannot be overwritten through these tokens. Standard signed upload token expiry is platform controlled (normally2h), independent of 60s read expiry. Signed uploads may remain usable briefly after cancellation, leaving private orphans; cancellation cleanup is best effort and operational GC is still needed. There is no claim of zero orphans or immediate URL revocation.

Before first submit, Edge HEADs every real stored object with service authority, verifies exact stored content length and content-type against the immutable manifest, GETs first16 bytes with Range and validates MP4 `ftyp` or JPEG FF D8 FF signatures. Every photo must pass before the financial submit RPC receives server-only `_media_validated:true`; a missing/mismatched/invalid file causes no reservation. This is bounded metadata/signature checking, **not** full MP4/JPEG decoding, duration/dimension verification, malware scanning, transcoding or AI moderation. Client duration/dimensions are bounded manifest data, not independently measured facts. Staff must review content. There is no automatic approval or invented external provider.

Feed/mine/saved/like/save contain no video playback URL. Covers and gallery images are signed only after `media_ready`, i.e. accepted submit. All ready available post projections, including social profile posts, sign ordered photo `image_urls` with60s TTL. One signing failure yields null in that position, preserving image order without diagnostics. Previously issued URLs may continue until expiry after blocking, deletion or removal. Draft covers may be null and image_urls empty without a failed fetch. Detail signs own ready pending/rejected media so owner can inspect status. Unavailable Saved entries remain exactly `{id,available:false}` with no image metadata/signing. Existing Storage files are checked via Storage REST; no SQL deletion of `storage.objects`.

`delete_video` keeps its name for compatibility and deletes either post kind. It hides the post atomically, releases a pending reservation once, and returns only a server-derived internal cleanup list: both video files or every photo path. Edge removes them through Storage REST. Existing account deletion discovers **all** private objects by owner metadata or the `kiko-videos/{owner}/` prefix; its retired-owner sweep also catches late photo uploads after signed-token use. The photo migration keeps this bucket/prefix and adds no new deletion worker or client policy.

Official primary source protocol checked 2026-12-02:

- [Storage signed upload authorization route](https://github.com/supabase/storage/blob/master/src/http/routes/object/getSignedUploadURL.ts): POST `/object/upload/sign/{bucket}/{path}` returns `{url,token}`.
- [Signed upload bytes route](https://github.com/supabase/storage/blob/master/src/http/routes/object/uploadSignedObject.ts): PUT returned token URL.
- [Object HEAD/info routes](https://github.com/supabase/storage/blob/master/src/http/routes/object/getObjectInfo.ts).
- [Signed read route](https://github.com/supabase/storage/blob/master/src/http/routes/object/getSignedURL.ts): POST `/object/sign/{bucket}/{path}`, `{expiresIn:60}` returns `signedURL`.
- [Supabase changelog](https://supabase.com/changelog): scanned current entries; no applicable REST Storage migration required. SDKs are not introduced here.

## Atomic economy and expiry

Every community access serializes the actor's wallet before owned video locks. Expiry locks only owned rows. Foreign reads/upload-ID collision checks do not lock inaccessible drafts. Foreign like/save(true)/comment/report writes acquire a SHARE lock only on a currently published target and recheck its state after waiting, so owner deletion/moderation cannot commit before a stale interaction write. Owned mutations serialize on the actor wallet. This avoids the crossed expired-draft lock cycle while preserving current-state writes. No diamonds are reserved for preparing/uploading files. First accepted submit debits available10, credits reserved10, records unique `{video}:reserve`. Approve reduces reserved10 and records commit without refund. Reject/delete/expiry releases reserved10 back to available once with unique release key. Published deletion/removal never refunds. Balance constraints, status checks, wallet/video locks and unique ledger keys enforce these transitions. All RPC/helper functions use fixed empty search_path and fully scoped data objects.

These exact transitions apply to a whole photo post, independent of image count. The additive photo wrapper delegates financial submit/review/release to existing functions. Both image and video preparation acquire the existing actor wallet lock **before** checking the upload UUID's media kind, so a competing photo/video preparation cannot exploit nullable video fields after waiting. A database trigger also makes owner/id/type/destination/media manifest fields immutable; normal caption editing and status transitions remain supported.

Daily checkin locks wallet; unique account/date in `checkins` and ledger prevents a second credit. UTC rewards `[10,10,10,10,15,20,25]`, contiguous seven-day cycle, day7 or missed day resets to day1. Duplicate daily call returns current wallet without another reward. `next_day/next_reward` describe the following claim after today's successful claim, or the current eligible claim if not claimed today.

Own stale draft >24h and pending >7days expire on that account's next community access (including wallet); reserved balance is released and status becomes failed. There is no cron/automatic global cleanup deployment. An inactive account's reservation remains until next access. Expired objects remain private and require operational GC. Staff moderation races serialize the same wallet-before-video order.

## Staff moderation (service-only)

No client/admin metadata flag grants staff rights. Internal Edge action requires `apikey` equal to the configured env-resolved service secret (constant-time digest comparison). This key already has full project privilege: staff tools must run on trusted servers and never ship it in an app/browser or logs. No additional secret provisioning is required.

Shape: `POST /functions/v1/community`, headers `apikey: <server service key>`, `content-type:application/json`, body `{action:"moderate",id:<UUID>,decision:"approve"|"reject"|"remove",reason?:<safe public English text ≤200>}` -> `{ok:true}`. No user bearer needed for this separately gated internal branch. Approve/reject operate pending only; same completed decision retries return ok. Remove operates published/removed only. Reject releases; approve commits; published removal has no refund. Safe rejection reason is exposed to owner, never staff notes. There is no normal-user report status action in this slice.

Trusted server alternative: Data API RPC `community_moderate` body `{p_id:<UUID>,p_decision:"approve"|"reject"|"remove",p_reason:null|string}` with service `apikey`. All PUBLIC/anon/authenticated EXECUTE grants are revoked. Staff must use supplied safe reason, not insert private review notes in it. Pending rows/report queues can be inspected through trusted server service credentials/dashboard only.

## Initial directory

26 real entries: country-only and one city in each of United States/New York, United Kingdom/London, France/Paris, Italy/Rome, Spain/Barcelona, Japan/Tokyo, South Korea/Seoul, Thailand/Bangkok, Australia/Sydney, Canada/Vancouver, Brazil/Rio de Janeiro, South Africa/Cape Town, Singapore/Singapore. No fake posts, GPS/maps or sample wallet credit are seeded.

## Photo migration and verification boundary — 2026-12-04

Migration `20261204061821_community_photo_posts.sql` is additive and generated by the pinned Supabase CLI. Apply after the existing account/community/social/commerce/account-deletion migrations. It requires the current closed public community wrapper, legacy private implementation, account deletion discovery/retirement helpers and existing private JPEG-capable bucket. It adds no user content or wallet credit. `media_type`/ordered `image_manifest` plus conditional row constraints distinguish actual JPEG posts; existing video constraints remain enforced. Prior public implementation and projection remain closed private helpers.

Local evidence: `.planning/2026-12-02-kiko-framework-review/feedback-photo-backend/`. The real Edge handler runs against controlled Auth/RPC/Storage transport in `photo_regression_test.js`; original unsupported-photo/signing failures were recorded before implementation. The full community Deno suite has63 passing tests; four environment-gated live SQL tests are ignored without explicit local fixtures. They include existing deletion/locking/integration tests and `photo_locking_test.js`, a deterministic two-session wallet-wait/photo-video collision regression.

The isolated PGlite regression executes the real original community migration, current social community authority wrapper, commerce migration, account-deletion discovery/retirement functions and additive photo migration against minimal local Auth/Storage fixture tables. It verifies40 cases including manifest immutability, no fake MP4, prepare-kind recheck after a controlled intervening photo insertion, 10-Diamond reservation/review/release, feed/relations/blocks/tombstones, complete photo cleanup, account-deletion discovery and helper ACLs. It does **not** establish separate-session locking, full hosted schema/RLS/Storage behavior or provider moderation quality. Root owns cloud review/deployment, real JPEG upload acceptance and native build/runtime checks. This worker performed no cloud writes or iOS build/run.


## Comment safety extension — 2026-12-04

`{action:"report_comment",comment_id:UUID,report_id:UUID,reason,details?:string|null}` returns `{ok:true}`. Reasons reuse spam/nudity/violence/harassment/misinformation/other; details are at most1000 Unicode characters. Auth/session validation and service-only database authority are unchanged. This reports the actual comment and its actual commenter. Own, missing, removed, blocked, unavailable-account and nonpublished-parent targets return `comment_unavailable`404. Both block directions and the parent author's visibility are checked. The SQL path repeats validation and visibility after target locks.

The UUID binds actor, actual target, reason and normalized optional details. An exact accessible retry returns success once; a different target/payload returns `report_conflict`409. Retries after a target becomes inaccessible return404. Records live in existing private.social_reports with source social/target_type comment, leaving original video/user/message identities, owner projections and keyset cursors intact. A target HMAC binds a removed UUID without retaining the raw deleted-comment identifier or copying comment text into the report.

Native peer Comment options offers Report comment and Block user. Reporting reuses the existing reason/details form and success→My Reports navigation. Failed retries retain the first payload. Block user opens Cancel/Block confirmation; after successful approval the screen drops the author's rows, fetches a fresh page and notifies the parent screen. Own Delete comment and swipe Delete remain. The app adds no local content cache.

Public comment bodies and post captions now pass database BEFORE INSERT/UPDATE text guards, including trusted/direct writes and caption edits. The deterministic baseline bounds input500/normalized4000 characters, uses NFKC, removes listed invisible format characters, and matches explicit severe abuse, direct threats, pornography and severe slurs with word boundaries and bounded letter separators. Ordinary travel examples including Pornic, Scunthorpe, Penistone, Essex, Niger and quoted Hell, Norway remain permitted. A rejected write rolls back with `content_not_allowed`400 and curated English copy: “This text is not allowed. Please edit it and try again.” This is a limited rule baseline, not complete multilingual or context-aware moderation. No provider, key, network cost or new consent is involved. Uploaded images/videos still require existing manual prepublication approval.

Trusted read/removal/dismissal/actual-commenter restrictions use the service-only support RPCs documented in support-operator.md. Removing a comment clears its report comment pointer and leaves other pending reports pending. The private accused identity remains bound while that account exists so existing account deletion can find and erase associated review notes, then SET NULL its profile reference. Reporter deletion cascades its reports and sent comments. Owners only receive their own reason/details/status and safe outcome; deleted targets cannot be reopened or used for restriction.
