# Kiko submission follow-up Implementation Plan

> **For agentic workers:** Use superpowers:subagent-driven-development or superpowers:executing-plans as applicable. Independent domains are assigned under dispatching-parallel-agents; root integrates and owns live mutations/builds. User authorization and current-plan location override template commit/approval/worktree steps.

**Goal:** Close comment safety, the public support URL and real email recovery as authorized by the user.

**Architecture:** Extend the existing comment/report/operator stack, add a public support route to the already-hosted legal function, and verify the existing native recovery route against real email infrastructure. Preserve session validation, no persistence, deletion and financial boundaries.

**Tech Stack:** UIKit, Swift5, iOS16, Supabase Postgres17/Edge JavaScript; no new paid service.

**Spec:** submission-three-items-spec.md

## Global Constraints

- English UIKit/Swift5/iOS16; no local content cache; retain original layout.
- No push or package/archive work; IAP accepted at existing scope; call presentation retained.
- Root owns cloud writes/QA/build/UI; workers own their named files only. No Git commits/pushes, external messages beyond the chosen recovery test, invented SMTP or user identities.
- Preserve Alex and ten content personas,13published works, wallet balances and one existing pending report. Only owned disposable QA can be cleaned.

## Review Focus

- A reported comment can disappear or its author/reporter can be deleted; status/history must remain private and correct without blocking cleanup.
- Reporting retries cannot retarget a UUID; blocking during a modal cannot reveal or act on inaccessible content.
- Text filters must handle case/obvious separator/width variants and edits without rejecting ordinary travel terms.
- Public support requests never read credentials/user data or change legal-route bytes/cache behavior.
- Recovery links may be expired, canceled or intercepted by mail scanners; never accept an arbitrary callback session or change an existing user's password for testing.

## Task 1 — Comment safety

**Files:** existing community Edge/index/tests, one CLI-created migration and regression SQL; existing VideoCommentsViewController.swift, SupportUI.swift/related support target copy, Community/Support tests; operator instructions.

**Interfaces:** community report_comment(comment_id,report_id,reason,details)→{ok:true}; support source social/target_type comment; trusted operator remove_comment with existing operation UUID/status CAS/audit semantics. CommunityService.block(authorID) already exists.

- [x] Add focused failing tests for other-comment report/block choices, exact payload and current own Delete; root native RED02 ran3 and failed on missing peer menus. RED01 had a broken HTTP fixture and was rejected. Final focused GREEN02:3/3; Block confirmation/cancel covered in unit, approved Block reserved for installed UI.
- [x] Add meaningful local/rollback Edge+SQL regressions for report identity/visibility/idempotency, text-filter bypass/ordinary text, operator removal/status and target/reporter deletion: SQL15groups, Edge/backends164pass+4explicitenvironmentignored; root repeated actual community75/0+4ignored and safetySQL15/0 on final hashes.
- [x] Implement minimal native/backend extension and run focused GREEN. Final focused4/0 and full176/0 supersede prior3/0 and175/0 after navigation fix. Approved Block/filtered refresh/Blacklist/Unblock and final report form/cancel observed in installed app; see native-ui-acceptance.md.
- [x] Root reviewed/applied migration and exact communityv6 source; actual isolated report→owner progress→trusted claim/removal/exact retry/dismiss→readback passed.18hostedHTTPchecks passed; both owned QA accounts normal deletion completed, Auth/comments/reports/audit0. Original pending report preserved.

## Task 2 — Public support URL

**Files:** privacy/core.js, new static support body module, supabase/tests/privacy_test.mjs; root updates support_settings through a CLI-created migration.

**Interfaces:** anonymous GET/HEAD /privacy/support, no-store/plain English text; existing /privacy and /privacy/terms unchanged; bootstrap.support_url returns canonical URL.

- [x] Add missing-route RED against the actual handler, then implement support body/route and GREEN:12/12 after expected3fail.
- [x] Root deploys privacyv3 with all4modules, applies20261204082235_public_support_url.sql, and verifies public6HTTP checks + live bootstrap canonical URL. Existing legal bytes match prior SHA256 exactly.
- [x] Native Help & Support receives live bootstrap URL and opens Safari. Long plain-text paragraphs prompted whitespace-only40column wrapping; final privacyv4 redeployed/source exact,6HTTPchecks passed and mobile readable wrapping actually observed. Original legal bytes remain exact.

## Task 3 — Email recovery and support

**Files:** existing AccountService/AccountStore/recovery views/Edge as findings require; current evidence directory only, no credential files.

**Interfaces:** existing recover request with kiko://auth/callback; reset only after validated recovery token; test recipient yhxy@kiko.com.

- [x] Inspect request/callback/session flow and public Auth email settings/MX. SMTP dashboard requires login and browser snapshots timed out; no SMTP setup/change claimed.
- [x] Send normal recovery to selected addresses only: yhxy then user-selected2350398216@qq.com, bothHTTP200 and user-confirmed receipt. Owned temporary accounts only, passwords/tokens never persisted.
- [x] User explicitly accepted email receipt/click scope and stopped further password-reset assistance after reporting no password fields. Full reset/new-login is NOT verified. Both temporary identities normal deletion accepted and Auth/profiles0 verified. Existing cancel/invalid-link lifecycle tests remain part of final suite.

## Integrated verification and delivery

- [x] Static membership/plist, relevant backend suites and final native176/0 under existing run authorization. Native129frozenfiles/49installedfiles exact; final UI runtime businessUUID00F70BC8-B868-3BF1-9809-85CF72867054. No Archive/distribution.
- [x] Independent integrated review found one Important hidden-navigation issue; validRED03 then minimal lifecycle fix/GREEN03 and focused re-review closed it. No remaining Critical/Important finding. Actual report list/detail/back, final comments/form and mobile public support checked.
- [x] Current plan, evidence README, delivery document and nonsecret project memory updated. Email explicitly accepted receipt/click scope; no complete reset/login or blanket App Store readiness claim.

## Progress

2026-12-04: Plan created after approved findings/user scope. User chose yhxy@kiko.com for the test recipient but has not demonstrated inbox access. Previous audit189files exactly matched172-test freeze; hosted13published works,8SKU catalog, pushfalse, support_urlnull, one pending video report. Own-session definer warning is intentional previously reviewed design; leaked-password protection disabled remains a separate baseline warning. No changes yet.

2026-12-04 progress supersedes the initial mail state: user confirmed yhxy receipt, then selected2350398216@qq.com and confirmed receipt/click. No password form shown; user expressly accepts this scope. Do not claim complete reset/login or ask for reset secrets. SupportURL live, native focused3GREEN, backend safety still in development. No push/IAP/package changes.

2026-12-04 final supersedes the preceding progress: three authorized findings closed at their specified acceptance boundaries. Comment safety/communityv6 and support/privacyv4 deployed, source exact; localSQL15/0, rootcommunity75/0+4ignored, hosted18/18, public6/6, finalnative176/0 and installedUI checked. QA cleaned and retained11users/13posts/44comments/Alex475/3friends/6saved preserved. Final source200files/native129files/install49files binding in submission-three-items/. No push, package, purchase, AI, signing, commit or distribution changes.
