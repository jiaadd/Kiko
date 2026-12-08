# User feedback acceptance — 2026-12-04

Scope and user-facing results: `docs/反馈修复与验收-2026-12-04.md`. Plan: `../user-feedback-fixes-plan.md`. Root owns integration/build/UI/cloud writes. Retained Alex and ten managed content accounts are never QA cleanup targets.

## Current native snapshot

`native-tests04.log`:163 tests/0 failures, result `/tmp/kiko-feedback-20261204-tests04.xcresult`. `photo-layout-red.log`:two meaningful failing regressions before fixes. `source-final.json`:188 source/resource/project files. `bundle-final.json`:49 files, built/installed exact. `runtime-sample.txt` attests UI-loaded business dylib UUID, not runtime-loaded test bundle. Earlier tests01–03 and build01 remain historical and may contain corrected fixture or compile failures.

## Hosted flows

- `ai-live.json`, `ai-flows.json`:four real replies, status, duplicate, history pages, empty-input denial, consent revoke/restore, 20 diamonds spent; final475/0.
- `social-live.json`:mutual friends, private remark create/edit/clear/third-viewer isolation, actual message and bulk notification read preserving message unread.
- `photo-hosted.json`, `report-progress.json`:three real JPEG uploads/preparation/submit/staff approve, signed gallery, like/save/comment/report/idempotent report and own support progress. Initial wrong-contract probes retained; corrected responses follow.
- `saved-verification.json`:six normal saved existing licensed works for Alex.
- `qa-cleanup-request.json`, `qa-cleanup-final.json`:normal post deletion and two normal account requests; zero Auth/profiles/wallets/remarks/post/Storage afterward, jobs purged not finished, eleven retained identities/thirteen published works preserved.
- `deployed-source-verification.json`, `cloud-*-source.json`:community5/social3/privacy2 active; five exact local/remote file comparisons and two public legal200/no-store reads.
- `cloud-final-sql-initial.json`:new private remark RLS on; authenticated direct table select false; community/social service RPC client/anon execute false, service true. One initial guessed function signature failed read-only before corrected pg_proc-based inspection.
- `cloud-final-issues.json`:security/performance/health checks complete, same two pre-existing warnings (Auth leaked-password protection setting and deliberately authenticated realtime-session helper). No new critical issue claimed. Private no-policy tables intentionally deny direct client access.

## Native observations

CUA inspected: Home visible Report → actual form; photo detail3pages with actual distinct JPEGs; MeFriends3 → real mutual list → chat; private Remark editor; News16unread→0 on first-level entry; upper-right call buttons; sequential microphone then camera system prompts; video/audio screens and end-return; AI four answers/history and475balance; Saved six loaded thumbnails; Post native picker selecting three licensed photos, compact250×300preview, white Photos title, discard clears selection and removes temp folder. No personal library photos selected, no Alex photo upload/charge caused by native preview checks.

Screenshots:01video call fixed,02Saved six,03Post three photos with Release visible,04profile readable name/Friends/balance.

## Explicit limits

User accepts call presentation and prior native Apple login popup. Formal com.kiko.app App Store query still returns no products; preserve truthful state and product IDs. No payment settlement, no fake balance/price. Real hardware camera not run. AI itinerary factual quality is not certified; current provider has no browsing. Four ignored local PostgreSQL concurrency tests were not executed. No source, signing, Git publication or production service changes after the final snapshot except documentation/review evidence.
