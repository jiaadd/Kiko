# Trip Planner design — 2026-12-04

## Approval and purpose

User explicitly chose one new feature and approved: Trip Planner,20Diamonds per saved generation, city/1–7days/budget/preferences input, daily itinerary and packing checklist, private My Trips, free viewing/manual editing, no charge on failure. This document records that accepted short design and the engineering decisions below; no new business approval is pending.

## Product

- Existing Ai page gains Trip Planner. Me gains My Trips. Keep the original5tabs, English UIKit/Swift5/iOS16 and existing visual palette.
- Form: destination city text2–80characters, integer days1–7, budget per person as positive whole USD1–100000, travel style from relaxed/culture/food/adventure, optional preferences0–500characters. Budget is an allocation preference, not a live quote.
- Generate for20Diamonds confirms the price. Result is a private editable trip: title, numbered days with morning/afternoon/evening suggestions, transport guidance, budget allocation summary and packing checklist. Each day should group nearby places. No real-time availability/geography guarantee or booking integration.
- Saved list opens detail; edit title/day text/budget summary/checklist free, toggle packed items, delete with confirmation. A completed plan stays readable after AI consent is withdrawn. There is no second paid feature, public trip feed, collaboration, route optimization or local/offline cache.
- All trip UI and errors are English. Generated content must be bounded, structurally valid and complete before charging. No truncated day lists. Reuse the fixed free SiliconFlow Qwen/Qwen3-8B service and existing versioned explicit sharing permission, showing the exact destination/days/budget/preferences fields being sent. No new provider/key/paid fallback.

## Approaches

1. Accepted: independently saved structured AI itineraries using existing wallet/Auth/provider, with free manual changes. This provides an additional persistent travel workflow and one explicit20Diamond generation.
2. Considered: Travel Journal/photo diary10Diamonds perbook. User chose the recommended Trip Planner instead; do not implement it.
3. Engineering choice: a separate trip-planner Edge module/private trip tables rather than changing existing5Diamond chat semantics. Shared wallet and consent remain authoritative.

## Contract and financial rules

- Edge POST action allowlist: bootstrap,generate,status,trips,trip,update_trip,delete_trip. Auth/service-key separation and verified user+session+JWT expiry follow existing assistant boundaries. No user-supplied owner,price,status,wallet or model.
- bootstrap returns wallet,price20,provider/ready/consent details and pending_request. generate takes request_id UUID + draft(destination,days,budget_usd,style,preferences), not an existing trip. Same UUID+same draft returns original status without invoking AI or charging twice; changed draft conflicts. One pending request per owner; no silent regeneration.
- Durable request/fence/180s expiry under wallet-first locking. Reserve20 on accepted generation; transactionally save valid trip and commit20 on success. Failure, invalid/truncated output, expired/revoked consent/session or failed persistence releases20 through the existing refund-debt-aware wallet boundary. Finisher is service-only; client cannot supply generated result to settle a request.
- Status/reload/history/edit/delete are free. If a response is lost, retain its original UUID/draft and check status/retry original. A server pendingB must not erase uncertain localA. Fresh app bootstrap recovers server pending work. Cron reaps abandoned reservations; stale finish cannot save/charge. Terminal deleted trips cannot be restored by retrying the generation request.
- Trip edit uses revision compare-and-swap and full bounded document validation, with operation UUID/hash for uncertain retry. Same operation exact retry returns current original operation outcome without reapplying; changed payload conflicts. Delete is idempotent, removes the personal document, preserves minimal generation terminal status so retry cannot recreate it; account deletion cascades all trip/request/edit records.

## Data and privacy

- Private tables with RLS and no anon/authenticated direct grants. Only service-role RPC facade; private helpers have empty search_path and explicit execute ACL.
- Trip/request ownership is tied to profiles via ON DELETE CASCADE. Existing normal Auth/profile deletion purges trip personal data. No new Storage/media or staff identity.
- Structured document max7days, each bounded text, checklist at most20items. User edits get the same validation; plain native labels/text only, no HTML/code execution.
- Update consent explanation, wallet ledger labels, economy documentation and existing English legal/support disclosures for20Diamond saved plans. Same recipient and purposes; no identity/profile/chat/social fields are sent with a trip draft.
- Preserve retained Alex+10personas/13posts/44comments/Alex475balance/3friends/6Saved. QA is isolated temporary owned account(s), no repeated gifts to retained users. No payment/catalog/signing/push/archive/Git publish changes.

## Acceptance

Meaningful local Edge/provider/SQL/native regressions before deployment, isolated real hosted generate→20Diamondsettlement→exactretry→list/detail→edit/toggle/reload→delete; failure/revocation/owner isolation/normal deletion. Native entry/forms/recovery/list/detail/edit/delete and existing full suite under already-authorized simulator testing. Freeze current source and bind installed artifact. One final independent review. Do not claim provider travel facts or live Apple purchase settlement from this work.
