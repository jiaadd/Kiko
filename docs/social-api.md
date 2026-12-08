# Social API

POST `/functions/v1/social` with the project's public `apikey` and actual user `Authorization: Bearer <JWT>`. No email, raw Auth errors, moderation notes, internal paths, or sessions appear in replies. Responses use `Cache-Control: no-store`.

## Actions

| Action | Request fields beyond action | Result |
| --- | --- | --- |
| profile | author_id | profile |
| profile_update | display_name, bio | profile |
| avatar_update / cover_update | id, image_base64 | profile |
| profile_videos | author_id, limit?, cursor? | existing CommunityVideo page |
| followers / following | author_id, limit?, cursor? | SocialPerson page |
| friends | limit?, cursor? | current user's mutual-friends SocialPerson page |
| friend_remark_update | author_id, remark | profile |
| blocked | limit?, cursor? | SocialPerson page |
| follow | author_id, value boolean | profile |
| block | author_id, value boolean | ok |
| report_user | id, author_id, reason, details? | ok |
| report_message | id, message_id, reason, details? | ok |
| conversation_open | author_id | conversation |
| conversations | limit?, cursor? | conversation page |
| messages | conversation_id, limit?, cursor? | conversation, items, next_cursor |
| send_message | conversation_id, id, body, image_base64? | message |
| message_read | conversation_id, message_id | ok |
| notifications | filter?, limit?, cursor? | notification page |
| notification_read / notification_delete | id | ok |
| notifications_read | none | ok, updated_count integer |
| unread | none | messages integer, notifications integer |

Pages return `{items:[],next_cursor:{timestamp,id}|null}`, limit 1–20 (default 20), descending `(timestamp,id)`, never offsets. Timestamps are ISO8601; identifiers UUID strings. `filter` is `all` (default), `likes`, or `system`. System currently returns an empty page: no fabricated announcements.

SocialPerson fields: `id,display_name,avatar_url,cover_url,bio,follower_count,following_count,friend_count,is_following,is_self,is_friend,remark`. Avatar is HTTPS or null. SocialConversation fields: `id,peer,available,last_message,unread_count,updated_at`. SocialMessage fields: `id,conversation_id,sender_id,body,image_url,created_at,is_owner,read_by_peer`. SocialNotification fields: `id,kind,actor,video_id,body,created_at,is_read`.

Display name trims and accepts 1–40 characters; bio trims and accepts 0–300. Both reject control characters. Messages accept 0–2000 characters, with nonblank text or image required. Reasons: `spam,nudity,violence,harassment,misinformation,other`; details 0–1000 characters. JSON is streamed and capped at 1500 KiB. Images must be base64 JPEG with JPEG header/end marker, maximum 1 MiB decoded; client re-encodes JPEG in memory. This is signature validation, not a full image decoder.

## Immutability and authorization

Client selects immutable request/message UUID once, retaining it in memory through response loss. Never change its content or invent a fresh UUID for a lost reply. Edge hashes the decoded image, and a service-only reservation binds UUID, sender, conversation, exact body and SHA256 **before** uploading. Server derives Storage path. Uploads use POST with `x-upsert:false`; an existing object is downloaded with bounded memory and compared byte-for-byte. A changed UUID payload returns 409 `immutable_conflict`. Text-only retries also compare exact body and conversation. Reports follow the same immutable UUID rule.

Every business RPC rechecks a real, live `auth.sessions` row and non-banned Auth user. Pair membership/block is checked before image upload permission and again in the commit RPC. A block during the upload can leave a private unreferenced object; it cannot create a delivered message. No deletion of Storage metadata via SQL. Orphan cleanup is a future operational task.

Canonical unordered pair has one conversation. Block removes both follows and denies both peers profile/video/chat access and sending; unblock restores no follows. Blocked conversations are omitted; defensive conversation presentation contains no peer/preview. A unique notification source index suppresses follow/refollow and like/relike notification spam; comment IDs identify individual notifications. Counts and notification visibility suppress blocked relationships and deleted/hidden video/comment targets. Read position is lexicographically monotonic and unchanged reads emit no hints. Send limit: 30/minute and 500/day per sender, serialized across pairs; image reservations: 60/hour; reports: 20/day. Reservation retries are quota-free.

## Storage and Realtime

`kiko-social` is private, JPEG-only, max 1 MiB, with no client Storage policies. Profile stores `social:<server path>` internally. Social/community sign this reference to HTTPS URLs for 60 seconds; private chat image URLs also expire after 60 seconds. Account's existing name update remains permitted; direct `avatar_url` column update is revoked. Account basic DTO still uses its original fields; its presentation must ignore internal `social:` references or refresh using social profile.

Only `public.social_events` is published. It contains recipient ID, random event ID, kind and timestamp; no peer, content or path. Subscribe only to INSERT, with recipient filter. RLS additionally requires matching `auth.uid()` and live session. Client has SELECT only. No profile/message/notification table is opened for Realtime. DELETE is never a client subscription because PostgreSQL Changes DELETE visibility has RLS limitations. Reload authoritative APIs on hint, foreground and reconnect. Lazy per-recipient cleanup keeps approximately 200 recent rows (SKIP LOCKED avoids waiting); no background job is installed.

Pair advisory lock precedes relationship/conversation/message and legacy community wallet/video locks. The migration moves the old community RPC implementation to private and adds a service-only wrapper; follow/block triggers unify rules for both Edge entry points. Mutations outside the service RPCs are unsupported. Monetary rules and upload reservation logic remain inside the original implementation.

## Errors and verification

Curated `{code,message}`: 400 invalid_input/invalid_request/invalid_media/invalid_action/upload_incomplete; 401 invalid_api_key/invalid_session; 403 account_disabled/forbidden; 404 unavailable; 409 immutable_conflict; 429 rate_limited; 503 auth_unavailable/social_unavailable/media_unavailable. Unavailable peers do not disclose block direction.

Auth/key resolver follows community: modern JSON `.default` publishable/secret keys first, legacy anon/service JWT fallback only when modern variable is absent. Modern and configured legacy public keys are accepted. Auth `/user` validates JWT before claims are used; SQL independently checks the session.

Regression sources are `supabase/functions/social/index.test.js` and `regression.sql`. They are authored but **not executed**. SQL fixtures require three existing users and sessions in an isolated rollback environment. No company users/messages/media were created by this implementation.

Official sources checked 2026-12-03: [changelog](https://supabase.com/changelog.md), [Postgres Changes requirements and DELETE caveats](https://supabase.com/docs/guides/realtime/postgres-changes), [RLS grants](https://supabase.com/docs/guides/database/postgres/row-level-security), [Storage policies and upsert](https://supabase.com/docs/guides/storage/security/access-control). Current changelog SDK/CLI changes do not require changes to this plain REST integration and pinned CLI migration generation.

## Review corrections (2026-12-03)

A shared server predicate now treats missing Auth/profile rows, Auth soft deletion (`deleted_at`) and an active `banned_until` as unavailable. It protects peer RPCs (including both image preparation and message commit), social identity/counts, conversations/previews/messages/unread, notifications and relationship lists. The new unapplied migration also replaces `community_visible` to hide unavailable video owners and filters unavailable authors from legacy comment pages. Cursors still advance over the original comment page; suppressing unavailable comments can produce shorter or empty pages with a next cursor.

The caller's own blocklist remains manageable: minimal ID/label only, no avatar, bio or counts; disabled targets use `Unavailable account`. Removing an existing block on a disabled target is permitted. A missing profile is removed from that list by cascade.

Account's direct authorized display-name UPDATE uses a dedicated, private SECURITY DEFINER trigger with empty search path and a recipient derived from `NEW.id`. Authenticated clients still cannot invoke private helpers, write hints or update avatar references. Hint insertion safely skips nonexistent recipients and catches only foreign-key failures from a disappearing parent, so noncritical events cannot prevent account/profile cascades.

## Profile cover and friends extension

`cover_update {id,image_base64}` follows the same <=1 MiB JPEG, immutable UUID/hash binding, no-upsert and prepare/commit authorization as avatar_update. Server derives `userID/cover/UUID.jpg`, stores only `social:<path>` in profiles.cover_url, and returns signed HTTPS cover_url (60 seconds) or null. Internal `_profile_cover_path` belongs to kiko-social; existing video `_cover_path` continues to belong to kiko-videos. Client fields and internal action names remain strictly rejected. Direct authenticated cover_url updates are forbidden; Account's display-name-only grant and basic DTO are unchanged.

`friend_count` is the real number of available users who follow the profile owner and are followed back, excluding blocks in either direction. It is independent of follower_count/following_count. Unavailable/blocked target handling is unchanged; a minimal blocked-list identity has cover_url=null and friend_count=0. No sample friendships or background images are created.

## Private friend remarks and visible News reads (2026-12-04)

`friends` accepts no author/owner identity. It lists only the verified caller's available, unblocked mutual follows, ordered by `greatest(outbound.created_at,inbound.created_at), friendID` descending with the standard keyset cursor. Me's Friends button opens this list. Profiles and friend-list swipe actions offer Set/Edit/Clear remark.

`friend_remark_update {author_id,remark}` writes only `(verified caller,friend)`. Empty text clears; otherwise the value is trimmed and limited to 40 Unicode codepoints with no C0/C1 controls. A real mutual friendship is required, checked under the same pair lock used by follow/block and after a live-session recheck. The response is `{profile:SocialPerson}`. `display_name` is always the public name; `remark` is a separate nullable, viewer-private field and `is_friend` reflects the current viewer's mutual relationship. iOS uses `preferredName` for its own lists, chat/call and profile heading. Public profile editing still uses `display_name`.

All normal person projections use the caller as viewer, including profile, followers/following/friends, conversation open/list/message peer and notification actors. Blocked-list identities always have `remark:null,is_friend:false`. Either side unfollowing clears both private labels; block removes follows and therefore labels. Profile foreign keys cascade both owned/target labels on account deletion. An edit emits only the owner's content-free social hint; repeated unchanged edits emit none. `private.friend_remarks` has RLS, no policies or direct client/service grants; the Edge service-only RPC remains its access path.

The visible News or activity screen submits one `notifications_read` batch for existing activity records. The server updates only the caller's notification rows, returning `{ok:true,updated_count:N}`. It never touches chat read positions. A statement UPDATE trigger emits at most one notification hint per changed recipient; insert/delete notification hints remain intact. iOS submits only when its scene/app/selected tab/top screen/window are active and unobscured, rechecks before the authorized request, refreshes rows/badge after acknowledgement, and retains unread state with a retry control on failure. Individual row taps navigate to content without one write per like. Private message read positions continue to require visible incoming rows in the entered chat.

Social profile post pages also support `media_type:"image",image_urls:[signedURL|null]`. Ordered `_image_paths` are signed from the private `kiko-videos` bucket for 60 seconds and removed from public output. Photos return `video_url:null`; unavailable tombstones contain no media references to sign.

Current local evidence: `supabase/tests/social_feedback_test.mjs` exercises real social SQL in isolated PGlite with minimal synthetic Auth/session/community fixtures; `supabase/functions/social/feedback_test.js` exercises the real Edge handler's validation, identity boundary and gallery signing. See `.planning/2026-12-02-kiko-framework-review/feedback-social/` for RED/GREEN logs. Native XCTest additions are authored and grammar checked by this worker; root owns actual native runs and hosted acceptance. Earlier verification paragraphs above describe the original implementation phase.
