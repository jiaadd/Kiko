# Trip Planner Implementation Plan

> **For agentic workers:** Use superpowers:executing-plans; root implements in this session. Independent builder/final review only when required by the skill; root exclusively owns cloud writes/build/UI/QA cleanup. User approval of the short feature design and development already received.

**Goal:** Add one working20Diamond Trip Planner with private saved editable trips and no charge on failed generation.

**Architecture:** New trip-planner Edge/provider and service-only private SQL state machine reuse existing wallet, session and SiliconFlow consent. UIKit trip service/state/screens connect existing Ai and Me entries. Existing5Diamond chat remains intact.

**Tech Stack:** Swift5/UIKit/iOS16, Foundation ephemeral transport, Supabase Postgres17/Edge JavaScript, fixed free Qwen/Qwen3-8B.

**Spec:** trip-planner-spec.md

## Global Constraints

- One new feature; English, original5tabs/palette, no app-managed local content cache, no new paid provider.
- Price20; days1–7, budgetUSD1–100000integer; city2–80, preferences0–500, styles relaxed/culture/food/adventure.
- Current unborn codex/foundation-auth checkout; no commits/worktree baseline fabrication, no pushes/archive/signing/push/payment changes. Existing runtime authorization persists.
- Preserve retained users and financial data. Tests use owned disposable identities and record sanitized results only.

## Review Focus

- Lost generation response and second-device pendingB cannot replace uncertainA or cause duplicate charges (Task1/2).
- Truncated/invalid7day output cannot commit; consent/session expiry and stale fence must release, not save (Task1).
- Deleted trip cannot be recreated by generation retry; exact edit retry and stale revision cannot overwrite a newer edit (Task1/2).
- Background/logout removes visible personal content and blocks stale callbacks without forgetting uncertain request identity inside active owner state (Task2).
- Profile cascade must erase requests/trips/edit payloads without altering other owners or retained content (Task1/3).

## Task1 — Private state machine and provider

**Files:** new CLI-created trip_planner migration; supabase/functions/trip-planner/{index,core,provider}.js; supabase/tests/trip_planner_test.mjs and trip_planner_sql_test.mjs. Existing wallet constraint expanded preserving all kinds; add trip_*ledger labels in laterTask2. Use separate expiry cron, existing consent; no current assistant route rewrite.

**Interfaces:** public.trip_action(uuid,uuid,text,jsonb,boolean,timestamptz)→jsonb; public.trip_finish(uuid,uuid,uuid,jsonb,text)→jsonb. Service-only. Provider generate(draft)→validated document. Public document: title,budget_summary,days[{day,morning,afternoon,evening,transport}],packing[{id,text,packed}]. Request projection: request_id,status,error_code,trip_id,draft,created_at; no fence/session/owner fields. Document revision starts1.

- [x] Write/run RED actual handler/provider cases for inputbounds,20pricing/work/retry/status/auth, invalid provider JSON/truncation/day count/no provider on read.
- [x] Implement exact handler/provider; GREEN localNode/Deno.
- [x] CLI migration new, SQL implementation+actual production SQL test harness: success/reserve/commit/release/fence/retry/conflict/expiry/refunddebt/consent/session/ownership/pagination/CASedit/delete/cascade/ACL. Run RED baseline and GREEN final; review SQL locks/ACL.

## Task2 — UIKit flow

**Files:** new Kiko/Features/Trips/{TripModels,TripService,TripState,TripViews}.swift; KikoTests/TripPlannerTests.swift; existing TravelAssistantViewController,CommunityMeViewController,CommunityTabBarController,WalletService and project membership.

**Interfaces:** TripServing.bootstrap/generate/status/trips/trip/update/delete; @MainActor TripState retains uncertain UUID/draft until observed terminal or explicit original retry. Service bound to exact AccountStore user. Newentrycallbacks route UIKit without bottom tab changes.

- [x] Add/run RED for missing native TripPlannerentry and state financial/recovery/edit contracts. Define minimal compile contract where needed; reject harness/import errors as product RED.
- [x] Implement form, price/permission confirmation, recovery progress/status/retry, MyTrips list, day/checklist detail, free edit CAS/retry/delete. Scrub/cancel lifecycle; loading/empty/errors/recharge wired.
- [x] Add project references preserving all existing build/signing settings; run focusedGREEN and static checker/plist.

## Task3 — Integration and disclosure

**Files:** economyJSON/docs, English legal body/generated publicdocuments, support copy/FAQ as needed, API/delivery docs and evidence trip-planner/.

- [x] Update20Diamondplan disclosures and exact fields sent to existing recipient; do not alter chat5/publish10/catalog/credits. Check generated legal/privacy/support routes and old unrelated flow.
- [x] Independent final review0Critical/Important; Node21/0,SQL17/0,existingAI+commerce41/0. SQL-first deployTripv1/privacyv5, exactsource/ACL/advisors. OwnedQA2/7days andnative1day,20charge/idempotency/edit/check/delete/negatives/consentrevoke→reaccept allverified. Both normalaccountpurges complete; protection jobs stillpurged, notfinished.
- [x] Native fullsuite187/0;135nativefiles unchanged;49installedfiles exact onQA+original; actualUIbusinessUUID match, testartifactUUID recordedonly. Nativeentries/form/list/detail/edit/reload/checklist/deleteconfirm+cancel; QAdevice deleted, originalAlex475 restored. Noarchive/commit/push. Finaldoc/evidence/plan/memory updated.

## Task4 — User follow-up after Trip Planner

User observed long AI conversations push History/Newchat/DataSharing offscreen and explicitly requests optimization after the new feature. Pin these controls outside the scrolling conversation, preserving their lifecycle/consent behaviors and visual style. Add meaningful long-conversation/scrolled viewport regression, verify actual installed UI. Do not interrupt Task1–3 completion or create another paid module.
- [x] Complete TripPlanner then fixed History/Newchat/Datasharing outside transcript. ValidRED1test18assertfails→GREEN1/0, included187fullsuite. Actual4431charreplybottom/history/open/newchat/sharing and visible softwarekeyboard verified. Readeranchor preserved. Final limitedreview0Critical/Important; maxaccessibilityfont notlive-tested.
