# Kiko Social and Messages Implementation Plan

> **For agentic workers:** Use superpowers:subagent-driven-development. Follow task ownership and the shared API contract below.

**Goal:** Deliver approved UIKit profiles, relationships, private chat, notifications, blacklist management and audio/video call interfaces.

**Architecture:** Verified Edge API and service-only SQL own business operations. A minimal recipient-only social_events table carries Realtime invalidation hints; the client reloads authoritative API data on events, foreground and reconnect. UIKit screens use ephemeral networking and cancel stale session work.

**Tech Stack:** Existing Swift 5/UIKit/iOS 16, Foundation URLSession REST/WebSocket, Supabase Auth/Postgres/Storage/Realtime.

**Spec:** docs/项目框架与功能盘点.md and user-approved requirements recorded in task_plan.md. This is implementation of the existing approved design, not a new approval request.

## Global constraints

- Project root /Users/shangbao666/Desktop/Project/Kiko. Preserve existing account recovery lifecycle, community economy and upload guarantees.
- Company Supabase link_6b0403d58eec81918317c6345bfbca37, Kiko dmbxaalmrqnypjprlwbx, Thingtill Org Singapore only. Workers do not deploy; root deploys after reviews.
- No build/typecheck/test execution/simulator/iOS runtime. Swift syntax parse, JS syntax and SQL AST checks allowed. Tests may be authored but are unexecuted. No fake users/messages/media/economy writes or emails. Negative authorization probes only.
- English product UI. No disk business cache or persistent drafts. Only credentials in Keychain. Image preparation in memory, ephemeral HTTP/WebSocket.
- Calls have controls, local permission handling and two video regions; no RTC, invented remote connection, call duration or persisted call message. No demo/exhibition labels in product.
- Unborn repository, branch codex/foundation-auth; no commit/push/merge. Use module2 baseline snapshots for review.
- Implementers own only their files, do not spawn agents. Root owns shared integration, project generation, deployment, canonical plans and documentation.
- Financial rules and commerce IDs unchanged. AI, IAP, support/legal/account deletion remain later modules.

## Shared contract (binding for backend and native)

Endpoint POST /functions/v1/social; apikey public key and Bearer actual user JWT. JSON action at top level. Curated {code,message} errors. Do not expose raw upstream diagnostics, email, session IDs or moderation notes.

All paginated calls accept limit 1...20 (default20), cursor {timestamp,id}. Responses {items:[],next_cursor:object|null}. UUIDs as strings, dates ISO8601. Stable descending (timestamp,id), no offset paging. Relationship tables gain created_at for stable cursors.

SocialPerson = {id,display_name,avatar_url:null|https,bio:string,follower_count:int,following_count:int,is_following:bool,is_self:bool}. Public info only. Blocked peer detail unavailable; blocked list may return own blocked target's minimal public identity. Counts exclude blocked relationships.

- profile {author_id} -> {profile:SocialPerson}
- profile_update {display_name,bio} -> {profile:SocialPerson}; name1...40, bio0...300, trim/control validation.
- avatar_update {id:immutableUUID,image_base64:JPEG} -> {profile:SocialPerson}.
- profile_videos {author_id,limit,cursor} -> existing VideoPage/CommunityVideo shape with freshly signed media.
- followers / following {author_id,limit,cursor} -> SocialPerson page.
- blocked {limit,cursor} -> SocialPerson page.
- follow {author_id,value:Bool} -> {profile:SocialPerson}.
- block {author_id,value:Bool} -> {ok:true}; true removes both follow directions; block denies profiles/videos/conversation access/sending both ways. Unblock does not restore follows. Existing community block action must enforce same rules.
- report_user {id:reportUUID,author_id,reason,details} -> {ok:true}; report_message {id:reportUUID,message_id,reason,details} -> {ok:true}. Reasons spam,nudity,violence,harassment,misinformation,other; details0...1000. Reporter can only target accessible peer/message; retry same ID immutable.
- conversation_open {author_id} -> {conversation:SocialConversation}; unique canonical user pair, no self-chat.
- conversations {limit,cursor} -> SocialConversation page.
- messages {conversation_id,limit,cursor} -> {conversation:SocialConversation,items:[SocialMessage],next_cursor}; available authorized pair only.
- send_message {conversation_id,id:immutableMessageUUID,body:string,image_base64:JPEG optional} -> {message:SocialMessage}. Body0...2000, require nonblank text or image. Image max1MiB after client JPEG re-encode. Same ID/content retry returns existing message; changed immutable payload rejected. Lost response never results in a fresh ID retry. Client pending state is memory-only, never fake-delivered. Edge authenticates and validates membership/block before image upload and before commit; no client-selected storage paths. Private image URLs max60s. Bounded per-user send limits.
- message_read {conversation_id,message_id} -> {ok:true}; monotonic last-read cursor, cannot mark foreign/nonexistent message. No read-event storm when cursor unchanged.
- notifications {filter:all|likes|system,limit,cursor} -> SocialNotification page; actual follow/like/comment triggers only, no synthetic system announcements. Suppress blocked/deleted/hidden targets. No private message body in notification rows.
- notification_read {id} / notifications_read {} / notification_delete {id} -> {ok:true} (own rows only).
- unread {} -> {messages:int,notifications:int}.

SocialConversation = {id,peer:SocialPerson|null,available:bool,last_message:SocialMessage|null,unread_count:int,updated_at:timestamp}. Blocked/unavailable conversations must carry no peer/message identity or preview; may be omitted. SocialMessage = {id,conversation_id,sender_id,body,image_url:null|https,created_at,is_owner:bool,read_by_peer:bool}. SocialNotification = {id,kind:follow|like|comment|system,actor:SocialPerson|null,video_id:UUID|null,body:string,created_at,is_read:bool}.

Private kiko-social bucket holds immutable JPEG avatar and chat images. No client storage policies. Avatar profile field stores private object reference, never a temporary signed URL. Social/community responses sign own allowed avatar reference to HTTPS; Account profile basic DTO remains compatible. Do not open profiles/messages table access for Realtime.

Realtime public.social_events {id:UUID,user_id:UUID,kind:messages|notifications|social|community|wallet|profile,created_at}. SELECT only recipient plus live session predicate, no client writes. Only hints, no peer/content/path. Publish INSERT only client subscription (never subscribe DELETE). Bounded recipient retention via lazy cleanup, no background job claimed. Triggers cover existing community likes/comments/follows/blocks/profile/wallet/video status and new messages/read/notifications. Client reconnect invalidates visible screens and badge. Server events remain authorization hints, never replace API authorization.

## Task 1: Social backend and contract implementation

**Owner files:** new supabase/migrations/*_social_messages.sql, supabase/functions/social/*, modifications to supabase/functions/community/index.js solely private avatar signing, and docs/social-api.md. Do not edit existing applied SQL migrations. New migration may replace community_author and add compatible triggers.

- [x] Read existing schemas/function/auth-key resolver and current Supabase docs; generate migration using pinned CLI migration new first.
- [x] Design canonical pair membership, stable paging/read position, sender UUID idempotency and immutable image upload flow, block serialization without deadlocks, notifications/realtime privacy.
- [x] Add tables/RLS/grants/service-only action RPC and triggers, own session check on every business RPC. Strict profile updates only through verified service for private-avatar reference integrity; keep account name update functional or explicitly coordinate any grant change.
- [x] Implement social Edge by reusing proven key/auth conventions, bounded JSON/body/media validation, authoritative RPC, private JPEG object signing/upload, rate limiting and error mapping. No uploads before permission checks; no upsert immutable objects; do not trust client reserved fields.
- [x] Author meaningful JS/SQL regression source for membership, block, read monotonicity, idempotency and disclosure boundaries. Do not execute test bodies.
- [x] Syntax/AST self-review and report .superpowers/sdd/social-messages-plan/task-1-report.md; no deployment.

## Task 2: UIKit social screens and service

**Owner files:** Kiko/Features/Social/* EXCEPT SocialRealtime.swift, CallViewController.swift (root owns these); KikoTests/Social*Tests.swift. Do not edit shared existing files or pbxproj.

- [x] Create SocialModels.swift and SocialService.swift matching contract. SocialService @MainActor init(configuration:AppConfiguration,account:AccountStore), generic call action fields uses account.authorized/APITransport. Expose currentUserID supplied init or service profile? Use init(configuration:account:userID:UUID). Root constructs once per session.
- [x] SocialProfileViewController(service:SocialService,community:CommunityService,authorID:UUID), onOpenProfile:((UUID)->Void)?, onChat:((SocialPerson)->Void)?, onVideo:((UUID)->Void)?. Own profile edit, bio/name/avatar memory JPEG, followers/following and published video grid/list. After edit root callback onProfileUpdated:(()->Void)? reload AccountStore profile; keep typing edits through unrelated realtime refresh.
- [x] SocialPeopleViewController(service:SocialService,source:SocialPeopleSource). Enum followers(UUID),following(UUID),blocked. onOpenProfile:((UUID)->Void)?. Loading/retry/paging, follow actions/unblock owned rows, real counts refresh on revisit.
- [x] ConversationsViewController(service:SocialService), onConversation:((SocialConversation)->Void)?, onOpenNotifications:(()->Void)?; paged server summaries/unread, no fake list data.
- [x] ChatViewController(service:SocialService,conversation:SocialConversation), onOpenProfile:((UUID)->Void)?, onCall:((SocialPerson,Bool)->Void)? (Bool true video). Messages text/image, per-message immutable pending ID/content retry, monotonic read only visible incoming records, paged history prepend without losing composer, image failure retry with same ID, no disk drafts. Controls available per current authorization; block/report via API. Empty/loading/error English states; both parties' actual images if available. API failures never mark sent.
- [x] SocialNotificationsViewController(service:SocialService), onOpenProfile:((UUID)->Void)?, onVideo:((UUID)->Void)?. all/likes/system filter, own read/delete, body from server.
- [x] All screens conform CommunityScreenLifecycle for refresh/end. End cancels tasks, invalidates generations and clears transient media, rows and composer. Refresh does not erase pending message/editor state. Modal media pickers and async callbacks reject ended sessions.
- [x] Add source-only meaningful model/state tests. Swift parse only; report task-2-report.md. Do not implement calls/realtime/project membership (root).

## Task 3: Session realtime, call interface and shared integration

**Owner root:** SocialRealtime.swift, CallViewController.swift, CommunityTabBarController, CommunityMeViewController, VideoFeedViewController, VideoDetailViewController, APITransport, Info.plist, tests, scripts/project/docs/plans.

- [x] Native WebSocket Phoenix1.0 envelope verified docs, authenticated recipient INSERT subscription, join/heartbeat timeouts, token refresh via AccountStore.authorized, bounded reconnect. Stop/background/logout closes tasks; foreground/reconnect reload. No tokens/logged payloads.
- [x] Root session shared service, News tab and unread badge, callbacks/profile/chat/video routing. Author entry from detail and grid paths. Me profile/relations/blacklist entries, own profile refresh propagation. Retain recovery lifecycle.
- [x] Audio/video UI full screen with peer identity, mic/speaker/camera toggle feedback, hangup; request relevant permissions on explicit call action. Local video preview only with granted camera, peer frame avatar, no false connected state/timer. Stop capture/mic state on background/end/dismiss/logout. Both video regions always visible.
- [x] Source static checks/project generation, unit source review, backend/native scoped reviews and fixes, broad final review on most capable model.
- [x] Root deploy reviewed migration and social/community Edge only, read back tables/ACL/RLS/publication/source hashes, security/performance/health issues. Negative probes no genuine users/messages/uploads. Record exact deployed identities.
- [x] Final docs/manifest/progress with checks and unverified live authenticated paths; no build/runtime claims.


## 2026-12-03 final delivery
All tasks complete within authorized static/iOS and negative-server boundaries. Actual migration20261203030026; socialv1/communityv2 ACTIVE,10negativeprobes pass;20RLS tables and sources/ACL read back. New cover_url/friend_count contract docs/social-api.md supersedes earlier DTO omission; original migration renamed only, SHA unchanged. Prototype restoration plan complete after C/D scoped fixes and final comment-paging fix. No builds/typechecks/runtime/test-body execution or real authenticated flow acceptance. Next module StoreKit1 wallet.
