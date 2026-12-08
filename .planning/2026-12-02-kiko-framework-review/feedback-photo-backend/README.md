# Photo backend worker — 2026-12-04

Scope: `/Users/shangbao666/Desktop/Project/Kiko`, only community Edge/tests, additive photo migration, API contract and this evidence directory. Root owns cloud deployment/hosted verification and native integration. No credentials, cloud writes, native builds or user fixtures belong to this worker.

## Contract accepted by root

`prepare_upload`: `{action,id,caption,destination_id?,media_type:"image",images:[{bytes,width,height}]}`; 1–9 ordered JPEG images, each 1..8 MiB, dimensions 1..8192. No video fields. Response `{id,media_type:"image",image_uploads:[UploadTarget|null],image_uploaded:[Boolean]}`; upload nonnull targets as raw JPEG bytes, then existing `{action:"submit",id}`. Existing video requests (including omitted media_type) retain their response shape.

Available post DTOs add `media_type:"video"|"image"` and ordered `image_urls:[String|null]`; image `video_url:null`, `duration_seconds:0`, first image as cover. Private paths never leave Edge. Unavailable Saved entries remain exactly `{id,available:false}`. Same 10 Diamond reservation/review/commit/release transaction.

## Findings

- Current `public.community_action` is a social live-account/pair-lock wrapper around `private.community_action_legacy`; preserve that boundary and existing wallet-before-owned-post ordering.
- Existing private bucket `kiko-videos` already allows `image/jpeg`. Store real images at `{owner}/{post}/image-N.jpg`. Account deletion enumerates all objects by owner or this bucket's owner prefix and late-token retirement uses the same rule; no additional bucket/worker permissions required.
- Existing video columns are nonnull; image migration must add a media discriminant, image manifest and conditional row constraints, keeping video uploads strict. No MP4 placeholder for photos.
- Supabase changelog index and current signed-upload/access-control docs checked; signed upload tokens are normally 2h and authorize upload independent of later RLS, while read signatures remain 60s. Cleanup is best effort; late uploads stay covered by account retirement sweeper.
- Pinned CLI `/tmp/kiko-supabase-cli-v2.81.3/supabase`; Deno actual binary `/tmp/hihey-deno-2.9.6` (initial directory-path attempt failed, corrected after file inspection). Generated migration `20261204061821_community_photo_posts.sql`; no schema applied remotely.

## Progress

- [x] Read workflow, assigned task and current API/SQL/Edge authority boundaries.
- [x] Send and accept exact photo contract with root; coordinate social profile signing worker.
- [x] Capture meaningful failing Edge/SQL regression before implementation (`edge-red.log`:12 failed/14 passed; `sql-red.log`: unsupported image preparation failed existing nonnull video duration constraint).
- [x] Implement immutable manifest, projections, photo preparation and cleanup using existing financial transitions.
- [x] Capture media-kind collision regression failing before wallet prelock fix (`race-red.log`), then pass real SQL regression with the corrected lock order.
- [x] Run local Edge suite and isolated SQL regression; document real results and hosted verification boundary.

## Next step

Root reviews/deploys migration/function and performs hosted actual-JPEG acceptance plus native integration. This worker made no cloud writes.

## Actual local verification

- Photo Edge:26/26 pass, real handler with controlled external transport (`edge-green.log`).
- Full community Edge suite:63 pass/0 fail/4 environment-gated live SQL tests ignored (`community-suite-green.log`, refreshed final run).
- PGlite:40/40 checks pass (`sql-green.log`), including real original community SQL, current social community wrapper, real commerce SQL, current deletion discovery/retirement functions and additive photo SQL. Auth/Storage are local fixture tables; hash equality helper is test-only. The deterministic intervening-row check is separate from live separate-session lock testing.
- Added `photo_locking_test.js` supplies the actual two-session actor-wallet wait/media-kind collision regression for an explicitly configured disposable local PostgreSQL. Not executed here; PGlite does not support independent sessions.
- Initial SQL green attempt caught SQLSTATE42702 in cleanup aggregate: unqualified `image` conflicted with PL/pgSQL loop variable. Qualified `x.image`/`x.ordinal`; subsequent complete SQL run passed.
- Original failed Deno directory-path invocation and absent historical plan filename were inspection errors only; corrected after file discovery. Pinned tools were not upgraded.
- `supabase migration list --local` could not connect to127.0.0.1:54322 (no local PostgreSQL service). No retry/startup or remote fallback; the in-memory PGlite results above are the actual SQL verification. Node syntax checks passed for the three new/changed community JS files.

## Current primary references

- [Signed upload authorization](https://supabase.com/docs/reference/javascript/storage-from-createsigneduploadurl): signed upload tokens remain usable for2hours; no claim that post cancellation revokes them.
- [Storage access control](https://supabase.com/docs/guides/storage/security/access-control): signed object access is authorized at signing; private bucket/service-only authorization remains essential.
- [Storage schema](https://supabase.com/docs/guides/storage/schema/design): metadata reads are permitted, object writes/deletion use Storage API rather than SQL.
- [Storage versioning alpha,2026-12-01](https://supabase.com/changelog/object-versioning-lifecycle-policies): versioning changes deletion semantics; this implementation preserves existing nonversioned buckets and account-deletion storage-configuration checks.
- [Data API exposure change](https://supabase.com/changelog/45329-breaking-change-tables-not-exposed-to-data-and-graphql-api-automatically): this migration creates no new public table; the replacement RPC has explicit service-only grant and closed helper ACLs.

## Reproduction commands

```sh
/tmp/hihey-deno-2.9.6 test --no-config --allow-env --deny-net supabase/functions/community
node .planning/2026-12-02-kiko-framework-review/feedback-photo-backend/sql-regression.mjs
```

## Migration and deployment notes

- Deploy `supabase/migrations/20261204061821_community_photo_posts.sql` before new community Edge code. Depends on existing community/social/commerce/account-deletion baseline. Existing social typed-read and later AI/promotional migrations remain unchanged.
- Table changes:media_type+image_manifest; allow null video path/bytes/duration only for images; conditional first-image cover/dimensions constraints; immutable media trigger. API helper changes:wrap prior projection and public community action; private wrappers and helpers revoke public/anon/authenticated/service execute, public API keeps only service execute. No financial transition function or wallet balance is changed.
- Photo/video prepares first acquire the existing wallet mutex, then inspect media kind/owned post. Existing foreign target checks do not acquire foreign draft locks. Existing reserve/commit/release and session/account checks remain delegated.
- Existing private bucket and `{owner}/...` prefix cover account deletion, including late retained-token uploads; no extra bucket/deletion RPC migration is necessary. Normal post delete enumerates all photo paths for Storage REST cleanup. Cleanup stays best effort, with existing GC caveats.
- Hosted real file upload/size/signature rejection, concurrent transactions, advisors/current schema ACLs and native UI acceptance remain root's checks. Basic JPEG signature checks do not decode image content or prove dimensions; staff review remains required.
