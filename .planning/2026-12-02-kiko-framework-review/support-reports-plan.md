# Kiko support and reports implementation plan

> For agentic workers: use superpowers:subagent-driven-development; sequential implementer, task gate, single final review, at most one final fix wave and one scoped rereview. No repeat approval: user requested continued approved module.

**Goal:** Complete free Help & Support/contact and private report progress plus trusted moderation operation.
**Architecture:** UIKit→SupportService→support Edge→service-only RPC; same existing report tables, private safe config/audit. No ticket system.
**Tech stack:** UIKit/Swift5/iOS16, Foundation ephemeral REST, Supabase SQL and dependency-free Edge JS.
**Spec:** support-reports-design.md in this directory (binding full Global Constraints and exact interface).

## Global Constraints
Only Kiko root /Users/shangbao666/Desktop/Project/Kiko; English/UIKit/Swift5/iOS16/com.kiko.app; no phone business disk cache. No builds/typechecks/test bodies/runtime/simulator/provider/mail/fixtures/actual moderation. Static syntax/structure/AST only. Cloud restricted reviewedDDL/Edge/readbacks/anonymous denials in companyKiko. No secrets/sourceTXT/gmail/Git mutations/cleanup; preserve five applied migrations and existing wallet/AI/account/social behavior. User supplied public support email yhxy@kiko.com; user-initiated mailto only, no ticket system. Source/backend readiness distinct from positive/native/mail acceptance.

## Review focus
1. Other-owner IDs/client status/operator-field injection and deleted/blocked targets: safe own status only, no accused metadata, no status mutation.
2. Identical UUID across report sources/equal timestamps/short-empty pagination/reentry: no lost, duplicate or wrong detail; preserve precise cursor.
3. Lost submit response then edited video report draft: immutable UUID+payload retry, no silent changed submission; logout rejects late results.
4. Trusted operation retries/concurrent stale status and target deletion: one audit+action atomic, invalid transitions/actions fail, no wallet change or falsely applied moderation.
5. Mail app unavailable/unsafe contact config/late response/foreground: explicit usable fallback and safe current account state; no automatic mail.

## Task 1: Integrated support source
Consumes existing AccountStore.authorized, APITransport, CommunityScreenLifecycle, Form/PrototypeUI, report APIs/tables and social_live gates. Produces spec frozen publicAPI, trusted RPC and native routes.
Files: new CLI supabase/migrations/*_support_reports.sql; supabase/functions/support/{index.js,core.js}; supabase/tests/support_test.js/support_regression.sql; Kiko/Features/Support/{SupportModels,SupportService,SupportReportsState,HelpSupportViewController,MyReportsViewController,ReportDetailViewController}.swift (small supportUI file if needed); KikoTests/SupportTests.swift. Narrow changes Settings/CommunityTabBarController/CommunityService/SocialService/SocialUI/VideoCommentsViewController; generated project; supabase/config.toml; scripts/probe_support.mjs; docs/support-api.md,docs/support-operator.md. Shared status docs/plans/rootdeployment owned by root.
- [x] Read actual original设置.png +举报拉黑.png and spec/current seams. Write meaningful unexecuted regression source for Focus1–5 before product source; no trivial/mirror tests/fixed sleeps/yields.
- [x] CLI --help then migration new; implement schema/config/status/owner-projection/operator atomic locks+idempotency and restrictive ACLs; no old migrations edits, no runtime DB fixtures.
- [x] Implement strict Auth-before-body Edge boundary and frozen read actions with no dependency; config entry; anonymous-only probe source expects401 for malformed bodies, RPCdenials42501. Implementer did not execute probes; root did after reviewed deployment.
- [x] Implement native safe config/contact/FAQ and identity+generation guarded pagedstate/reportdetails, exact source-aware cursor. Actual root injection/Settings and three submission-success routes. Freeze video retry payload; preserve existing social idempotent retry. Clear on logout/background/reenter authoritative refresh.
- [x] Static checks only; document actual API, trusted operator limitations and exact signatures, no admin dashboard/pretend moderation/mailboxverification. Report exact commands/output and named unexecuted coverage in task-1-report.md; no broad shared status edits.

## Task 2: Root integration/delivery
- [x] Task1 independent spec+quality gate, scoped fix loops; final whole-module review with rulings/minors; exactly one final fix wave/rereview, I1/M1 closed.
- [x] Reviewed migration/support deployment; remote20261203063655 rename byte-identical. 4SQL/2Edge source/RLS29/ACL/contact/FK/index/trigger readbacks matched; prior6functions/five migrationfiles unchanged. 11anonymousprobes pass;12businesscounters0. Advisors allcomplete with retained documented findings.
- [x] Final151-entry source manifest/staticevidence/README/module record/taskprogress updated and JSON/hash checks matched. Distinguish backend delivery from unexecuted positive authenticated/admin/native/mail acceptance. All snapshots/unborn checkout retained; nextmodule accountdeletion research saved, APNs follows.
