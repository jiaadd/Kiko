# Social feedback fixes · 2026-12-04

Worker scope: social UIKit, Friends entry, private remarks, social Edge and one additive migration. Root owns hosted deployment and all native builds/runs. Existing task plan remains root owned.

## Findings

- News/notification controllers currently call `notification_read` only on a tapped row or `notifications_read` from a manual button. Entering the visible News tab does not persist a batch read.
- Existing `notifications_read` is one SQL UPDATE but its row trigger emits one invalidation per notification; use a statement UPDATE transition trigger with one distinct recipient hint, retaining INSERT/DELETE row hints.
- Me Friends is a UILabel; no mutual-friends list action exists. `social_person(viewer, person)` already owns all normal SocialPerson projections and is the correct place for viewer-only remark fields.
- New contract: `friends` with limit/cursor only; `friend_remark_update` with author_id/remark. Empty remark clears, otherwise 1–40 Unicode scalars without controls. Response `{profile: SocialPerson}` adds `remark` and `is_friend`. Public `display_name` remains unchanged. Native `preferredName` uses a valid private remark before the public name.
- Remarks require mutual follows and disappear on unfollow/block; both profile foreign keys cascade on deletion. Remark hints target only the owner. All API access remains the verified Edge plus service-only RPC.
- Photo backend contract: `_image_paths` signs in order into `image_urls` using kiko-videos and a 60 second TTL. Internal paths never leave Edge.

## Progress

- Read workflow and selected plan, systematic debugging/TDD/Supabase guidance. Official current changelog and RLS guide checked; no SDK change.
- Captured failing isolated PostgreSQL and Edge regressions before changes: `sql-red.txt` has 13 expected feature failures; `edge-red.txt` has 3 expected new-contract/gallery failures and 1 passing tombstone case. The first harness run needed savepoint recovery after expected SQL exceptions; this was corrected before the recorded SQL RED run.
- Implemented new migration `20261204061841_social_feedback_friends_and_reads.sql`, strict new Edge actions and ordered profile-gallery signing. Root reviewed and deployed these frozen backend sources as social v3; this worker made no hosted writes.
- Native completed and frozen: Me Friends is a real button routed to the mutual list; list swipe/Profile options set/edit/clear the server remark; private preferred name and public secondary identity display together. Chat/Call owner was sent the `preferredName` contract and owns those edits.
- Added visible-only batch read lifecycle to News/activity lists, submission-time visibility recheck, one in-flight request with refresh coalescing, acknowledgement-only row/badge refresh, visible retry after failure, session cancellation fencing. Removed per-row notification read writes. Chat read logic is untouched by this worker.
- Added 7 native tests in existing test files: private-name decoding, public/private profile identity, actual Friends button/cancelled action, batch acknowledgement, hidden submission check, failure/retry, late response after session end. These are source-only/grammar checked by this worker; root owns execution.

## Final local checks (frozen snapshot)

| Check | Result | Evidence |
| --- | --- | --- |
| Real social SQL in isolated PGlite | 13 passed, 0 failed, exit 0 | `sql-green.txt` |
| All social Edge tests | 9 passed, 0 failed, exit 0 | `edge-green.txt` |
| Swift grammar | 10 app + 2 existing test files, exit 0 | `swift-parse.txt` |
| Xcode project structure | Earlier check failed `App source membership mismatch` during root's concurrent photo-source creation; no project mutation by this worker. Root resolves membership for unified build. | Reported to root |
| Native build/runtime/XCTest | Not performed by this worker | Root-owned gate |

Commands:

```sh
node supabase/tests/social_feedback_test.mjs /tmp/hihey-pglite/package/dist/index.js
/tmp/hihey-deno-2.9.6 test supabase/functions/social/index.test.js supabase/functions/social/feedback_test.js
swiftc -frontend -parse Kiko/Features/Social/{SocialModels,SocialService,SocialUI,SocialPeopleViewController,SocialProfileViewController,ConversationsViewController,SocialNotificationsViewController}.swift Kiko/Features/Community/{SocialRouter,CommunityMeViewController,CommunityTabBarController}.swift KikoTests/{SocialModelTests,SocialAuthorizationTests}.swift
```

Frozen worker source hashes are recorded in `source-sha256.json`; root's later acceptance identifies its final combined snapshot separately.

### Native fixture correction after root's actual run

Root's `feedback-root/native-tests02.log:1020` caught an exception in `testMeFriendsCountIsARealButtonAndSessionEndInvalidatesItsAction`: the fixture directly dequeued a supplementary view before the collection completed its initial reload/layout, when its internal data still reported zero sections. This was test setup, not an application datasource returning zero sections. The fixture now mounts the real Me controller in a window, reloads/layouts its collection, asserts one section and zero posts, and obtains the displayed header through `supplementaryView`. It retains actual Friends button events and the session-end no-action assertion. No App source changed. `friends-fixture-parse.txt` is exit-0 grammar evidence; root owns the rerun and must confirm runtime behavior. The test-file entry in `source-sha256.json` was refreshed for this correction.

## Files owned/changed

- App: `Kiko/Features/Social/SocialModels.swift`, `SocialService.swift`, `SocialUI.swift`, `SocialPeopleViewController.swift`, `SocialProfileViewController.swift`, `ConversationsViewController.swift`, `SocialNotificationsViewController.swift`.
- Community social wiring only: `Kiko/Features/Community/SocialRouter.swift`, `CommunityMeViewController.swift` (Friends button only), `CommunityTabBarController.swift` (Friends and activity badge callbacks only).
- Native test sources: `KikoTests/SocialModelTests.swift`, `SocialAuthorizationTests.swift`.
- Backend: `supabase/functions/social/index.js`, `feedback_test.js`; `supabase/migrations/20261204061841_social_feedback_friends_and_reads.sql`; `supabase/tests/social_feedback_test.mjs`.
- Documentation/evidence: `docs/social-api.md` and this `feedback-social/` directory. No Chat/Call/Wallet/community media Swift or community Edge edits.

## Verification boundary

Local PGlite uses synthetic isolated Auth/session/community schema fixtures and real social SQL. It does not prove hosted Auth/Realtime, lock concurrency or native rendering. Root will own those checks.

Official references consulted: [Supabase changelog](https://supabase.com/changelog.md) and [RLS guide](https://supabase.com/docs/guides/database/postgres/row-level-security). The pinned CLI generated the additive migration; no SDK, language, deployment target or signing changes.
