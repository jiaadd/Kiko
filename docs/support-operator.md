# Trusted support report review

There is no admin dashboard or client moderation endpoint. A trusted server operator with service_role may call this RPC from a secure operational environment. Never put that credential or an operator claim in the app, Edge public request, user_metadata or public configuration.

## Exact RPC

```sql
public.support_review_report(
 p_operation_id uuid,
 p_source text,
 p_report_id uuid,
 p_expected_status text,
 p_new_status text,
 p_action text,
 p_operator_id text,
 p_private_note text,
 p_restriction_until timestamptz default null
) returns jsonb
```

`p_source`: video/social. IDs are scoped by source, so colliding UUIDs cannot select the wrong table. Operator identifier is nonempty after trim, at most 120 characters; private note is required (empty allowed), at most 2000 characters. Supply one new operation UUID per intended review and retain its entire payload for retries. No report target, outcome, owner, accused account or arbitrary public text is accepted.

Allowed transitions: pending→reviewing/resolved/dismissed; reviewing→resolved/dismissed. Terminal reports are immutable through this RPC, except an exact retry returns the already committed operation result. Status mismatch raises `status_conflict`; different payload for an existing operation UUID raises `operation_conflict`. Invalid forms/transitions raise `invalid_request`/`invalid_transition`.

Actions:

- `none`: review only; restriction expiry must be null. Reviewing clears terminal metadata; resolved outcome `reviewed`; dismissed outcome `no_violation`.
- `remove_video`: video source + resolved only, null restriction expiry. Stored target must still be published with committed reservation. Lock and set status `removed`; outcome `content_removed`. Missing/deleted/nonpublished/uncommitted targets raise `target_unavailable`. No refunds, wallet, reservation or ledger updates.
- `remove_comment`: social source + actual comment target + resolved only, null expiry. Locks the real commenter and parent owner profiles, published parent video and actual nonremoved comment before the report. Soft-removes only that comment; outcome `content_removed`. Does not remove the post, change media review or touch wallet/ledger. Missing/removed/forged targets raise `target_unavailable`.
- `restrict_account`: resolved only. Target is the reported video's stored author or social report's stored author; never the reporter. Expiry must be strictly future and at most 365 days from execution. Does not shorten an existing ban: writes greatest(existing expiry, requested expiry) to `auth.users.banned_until`. Existing Auth/social availability and completion gates check bans. Missing/deleted targets fail `target_unavailable`; invalid expiry fails `invalid_restriction`. A message report additionally locks its retained message and checks actual sender equals stored reported author and differs from reporter, so a forged report against one's own message cannot restrict the conversation peer. Physically deleted message/video targets fail even when the author still exists. A comment report additionally checks its retained comment's actual user_id equals the stored accused author and differs from the reporter, its parent remains published, and it has not been removed; missing/removed/forged targets cannot ban another account.

Safe outcome is derived by the server. Terminal reviewed_at uses server time; reviewing has null outcome/time. Result: `{operation_id,source,id,status,reviewed_at,outcome}`. Never expose the audit/operator note to reporters.

## Atomicity and locks

One transaction includes state CAS, target action and immutable audit insert. Advisory transaction mutex `hashtextextended(operation UUID,6096)` serializes operation UUID reuse, including concurrent requests for different reports/sources. An already committed exact payload is returned before target checks/expiry validation; retry does not shorten/reapply bans or remove twice. A changed payload fails.

Target references are first read without a report lock. Then targets are locked before the report: removal derives the retained video's stored author, locks that author's profiles row FOR KEY SHARE, then locks the matching short_videos row FOR UPDATE and revalidates video identity, stored author, published status and committed reservation before taking the report lock; restriction locks auth.users FOR UPDATE, profiles FOR KEY SHARE, then retained video/message FOR KEY SHARE. Restriction revalidates target references after locking the report FOR UPDATE. Deletion uses target-before-dependent-report FK SET NULL updates, so review cannot hold the report while waiting for a target deletion. Status-only review takes only its report lock. The removal profile lock also covers the existing `social_video_hint` AFTER UPDATE → `private.social_community_event` → `private.social_hint` → `social_events` insert dependency: the social_events.user_id FK requires KEY SHARE on the video's author profile. Author deletion locks that profile before cascading to short_videos. Taking profile before video therefore avoids the former video→profile versus profile→video cycle, including the implicit hint FK lock. A missing/deleted author or changed/unavailable video fails before locking the report. Distinct operations on one report serialize on that row and CAS rejects the loser. PostgreSQL transaction failures roll back audit, action and status together.

`private.support_review_audit` has no target/reporter FK so deletion cannot erase evidence or a retry result. Its immutable JSON payload, source/report ID, private operator/note, result and server time are inserted once. UPDATE/DELETE trigger rejects mutation. No public/anon/authenticated/service_role table grants; privileged database administration may inspect audit/config using SQL. service_role gets only EXECUTE on the two public support RPCs; helpers are explicitly revoked. Existing report RLS stays enabled and existing client grants stay revoked.

Progress retains own reason/details/status after target FK SET NULL. Social target_type stays immutable. Reporter FK deletion still cascades reports. There is no inbox integration, mail verification, account deletion implementation, automated moderation, appeal/ticket system or scheduled suspension workflow here.

## Acceptance boundary

DDL/functions and unexecuted regression sources only in this implementation. No moderation call, suspension, media removal, user/report fixture, provider/payment call or authenticated acceptance was executed. SQL/PLpgSQL AST parses syntax only; it does not validate runtime schema binding, permissions or concurrency. A trusted operator must separately perform authorized acceptance in an isolated environment before relying on runtime behavior.


## Safe comment review workflow — 2026-12-04

Use a trusted service-role RPC client or privileged SQL session. No service credential belongs in the app, support website, user_metadata or public requests. These commands are operator instructions; their example inputs do not authorize production moderation or resolve any existing report.

1. Read a bounded pending queue, then open one exact report. Queue cursors use the original `(created_at,id,source)` tuple; pass `next_cursor` unchanged to continue. `status` accepts pending or reviewing, default pending; limit1–20, default20.

```sql
select public.support_operator_reports('reports', '{"status":"pending","limit":20}'::jsonb);
-- Supply report_id from that result in the secure client's bound parameters.
select public.support_operator_reports('report',
  jsonb_build_object('source','social','id', :'report_id'));
```

2. Check `source=social`, `target_type=comment`, current status, submitted reason/details and `target.available`. Available comment evidence contains its actual comment_id, video_id, author_id and current body; an erased target is exactly `{available:false}`. This trusted evidence is never part of owner My Reports. Never derive an accused account from a reporter's details or an operator-supplied author ID.
3. Optionally claim pending→reviewing with action none using one fresh operation UUID and the expected status pending. Keep that full operation payload for retries. A competing review gives status_conflict; reload instead of overwriting. For a final decision allocate a different operation UUID, use the current expected status, and bind the operator ID/private note in the secure client.

```sql
-- psql bound-variable notation; supply a fresh operation_id before first execution.
select public.support_review_report(
  :'operation_id'::uuid, 'social', :'report_id'::uuid,
  'reviewing', 'resolved', 'remove_comment',
  :'operator_id', :'private_note', null);
```

4. To dismiss, use action none/new_status dismissed; to restrict the actual author, use action restrict_account/new_status resolved and an explicitly chosen future restriction_until no more than365days away. All use the same signature, exact-payload UUID retries, expected-status CAS and private audit. Do not issue both removal and restriction under one operation UUID. After removing a comment, the retained target is unavailable, so later target actions reject; review the evidence and choose the intended action first.
5. Read the report again through the operator RPC and verify status/outcome plus target visibility. Owners can independently refresh My Reports. Removal returns content_removed; dismiss returns no_violation; restriction returns action_taken. No batch action or automatic resolution is installed.

### Comment locks, deletion and privacy

Comment submission holds its UUID mutex, canonical relationship pair locks, profiles FOR KEY SHARE in UUID order, parent video FOR SHARE, then the actual comment FOR SHARE, then a preexisting report FOR UPDATE. It bypasses the unrelated wallet/expiry path and rechecks live sessions, target authors, both blocking directions and published visibility before writing.

Operator comment removal locks both commenter and parent-owner profiles FOR KEY SHARE in UUID order before video FOR SHARE, comment FOR UPDATE and report FOR UPDATE. This covers the implicit social-hint profile FK locks and agrees with profile→video→comment→dependent-report deletion cascades. Comment restriction locks actual auth target first, its profile and parent owner profile, the retained parent/comment, then report; it repeats the actual sender and report binding checks after acquiring locks. Status-only decisions take their report lock. The existing public review wrapper still rejects erased operation hashes before calling the extended private body. No private helper/table gains a client grant.

Soft/physical comment removal clears comment_id and retains target_type comment and the private accused author_id while that account remains. No comment body is copied into the report. The HMAC target fingerprint prevents UUID retargeting after its raw ID is cleared. The existing native account-deletion worker can still select all that author's review notes using author_id, erase audits under its original lease guard, retire their operation hashes, delete sent comments and SET NULL the remaining accused identity. Reporter deletion removes its own reports and audit notes. An erased operation retry returns operation_expired, so a private note cannot be recreated. Other reporters keep their submitted reason/details, safe status/outcome and classification. Existing pending reports stay pending unless explicitly reviewed.

Local regression now exercises the real review and account-purge SQL with isolated Auth/Storage fixtures, including remove→author purge→audit absence→operation_expired and reporter purge. It does not prove separate-session races, hosted Auth behavior or service-role credential management; root integration evidence records native/hosted verification separately. The previous “unexecuted” acceptance paragraph describes the original module6 delivery, not this extension's local test results.
