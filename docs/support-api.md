# Help & Support API

Module 6; English UIKit app, authenticated reads only. No ticket creation, mail delivery service, moderation route, provider request or payment operation.

`POST /functions/v1/support` needs the configured project public `apikey` and a real Auth Bearer. Responses use `Cache-Control: no-store`. The Edge checks method/key, verifies `/auth/v1/user`, binds authenticated nonanonymous `sub`, `session_id` and unexpired claims, then reads JSON (32 KiB maximum). SQL checks the actual live session before and after every read. No SDK/provider dependency.

## Frozen actions

- `{action:"bootstrap"}` returns `{support_email:"yhxy@kiko.com",support_url:null,faqs:[{id,title,body}]}`. FAQ topics: account/recovery, video availability, Diamonds/check-in/purchases, AI consent/history, reporting/status, blocking. Server-owned `private.support_settings` is the sole source. Native rejects invalid config and offers reload.
- `{action:"reports",limit?:1...20,cursor?:{timestamp,id,source}}` returns `{items:[SupportReport],next_cursor?:{timestamp,id,source}}`. `source` is `video` or `social`; IDs are UUIDs; timestamps are lossless ISO strings (including microseconds). Order: immutable `created_at DESC,id DESC,source DESC`. Exact source participates in both keyset comparison and native identity. Native dedupes `(source,id)` and rejects cycling cursors.
- `{action:"report",id:UUID,source:"video"|"social"}` returns `{report:SupportReport}`; missing/other-owner returns the same generic 404. Does not join/reopen targets, even after blocking/removal/deletion.

`SupportReport`: `{id,source,target_type:"video"|"user"|"message"|"comment",reason,details,created_at,status:"pending"|"reviewing"|"resolved"|"dismissed",reviewed_at?,outcome?}`. Nullable details/reviewed_at/outcome may appear as JSON null. Outcomes: `reviewed`, `content_removed`, `action_taken`, `no_violation`. No target ID, title, media, avatar, profile, accused-user metadata, evidence, operator identity or private notes. Own submitted details remain visible.

Every action uses an exact field allowlist; owner/status/operator fields and internal review actions are rejected. Error envelope `{code,message}`: `invalid_api_key` 401, `invalid_session` 401, `invalid_request` 400, `not_found` 404, `support_unavailable` 503, `method_not_allowed` 405. English error messages are curated; upstream details are never relayed.

Trusted internal read RPC: `public.support_action(p_user_id uuid,p_session_id uuid,p_action text,p_payload jsonb default '{}') returns jsonb`, EXECUTE service_role only. Private tables/view/helpers have no public/anon/authenticated access. Existing submission actions, IDs, limits and payloads are unchanged.

## Native flow

Settings → Help & Support → FAQ / Contact Support / My Reports. The app root injects one identity-bound `SupportService` into Help, CommunityService and SocialService. Video/user/message success dialogs offer My Reports. The video modal captures its parent navigation before dismissal; retries retain exactly the original report ID/reason/details and guard canceled/ended generations. Existing social retry preserves its original fields.

Contact opens only on tap using URLComponents `mailto`, server-validated address and subject `Kiko Support`. No body/account data or automatic send. Open failure offers address + explicit Copy. Optional website appears only for a valid HTTPS config and opens on tap. Delivery/client availability is unverified.

Reports refresh on entry/foreground, pull to refresh, explicit older/retry/refresh footer (including short/empty pages). Detail is read only, with explicit reload and no target navigation. Cancellation/generation fences suppress old successes/errors/busy cleanup. Disappearance/background/logout scrub config and report memory; no phone disk cache. Account-bound service rechecks identity around authorization.

Target FKs use SET NULL, retaining reporter-owned progress after physical target deletion. Social target_type is derived before insert and immutable on update, preserving message classification after message_id becomes null. Reporter deletion still cascades its reports. This is a progress/ownership rule, not account deletion implementation or a full retention policy.

## Verification boundary

Swift 5 parse, JS syntax, Ruby project structure/generator and SQL/PLpgSQL AST only. Regression sources are authored but unexecuted. No build/typecheck/test bodies, simulator, authenticated native/database acceptance, mailbox verification, actual moderation or mail send. Anonymous probe source is provided separately and was not run by the source implementer.


## Comment reports — 2026-12-04

Comment submission is community `report_comment(comment_id,report_id,reason,details)`; My Reports continues source `social`, target_type `comment`. The existing capitalized target label already renders “Comment report”, so no extra source/cursor type or native target lookup is needed. The owner list/detail projection contains no comment ID/body/author/operator fields. Existing post/user/message submissions remain supported.

Service-only `support_operator_reports(action,payload)` adds trusted pending/reviewing list and individual report reads with actual current target evidence. It is never exposed as a public support Edge action. Existing `support_review_report` now permits `remove_comment` for social/comment reports, resolved only, with no expiry; restrictions independently revalidate the actual retained commenter. Ordinary comment removal clears the comment pointer while retaining its private accused binding for existing account-deletion audit cleanup. Account deletion removes that audit and then nulls the target identity; the reporter retains only safe progress. See support-operator.md for exact operator commands and safeguards.

The reports FAQ now includes post, comment, user and message reports. Its ID/order and unrelated FAQ entries are preserved. Current support website configuration is independently managed by the submission support task.
