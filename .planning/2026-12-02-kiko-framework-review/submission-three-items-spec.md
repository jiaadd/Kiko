# Kiko submission follow-up specification — 2026-12-04

## Authorized outcome

User asks to complete the first three findings from the immediately preceding review: comment safety, public support URL, and real recovery/support email closure. User explicitly excludes push and packaging and accepts the existing IAP scope as complete. Keep the agreed call presentation. Preserve English UIKit/Swift5/iOS16, current prototype layout and no app-managed local content cache. Do not change Team/signing, purchases/catalog/economy, retained users/content, or publish to App Store/Git.

## 1. Comment safety

Other people's comments get an options menu with Report comment and Block user; own comments retain Delete. Reporting uses the existing reason/details form and My Reports, targets the actual comment/author, rejects own/deleted/inaccessible/blocked targets and stays owner-private. Exact request: community action `report_comment`, `comment_id`, `report_id`, `reason`, `details`; response `{ok:true}`. Retried UUIDs do not create another report or change target. Use existing `social` support source with `target_type:comment` so old video/user/message report identities and cursors remain unchanged.

Add server-side filtering of explicit abusive public text without adding an external AI provider or extra consent/cost. Bound normalization and explicit severe-content rules; reject with a safe English error, allow ordinary travel discussion and quoted place names. Enforce at the database write boundary so edits and alternate APIs cannot bypass it. Keep photo/video prepublication review. Rules are a baseline rather than a claim of perfect multilingual detection.

Trusted operators can read pending reports and resolve comment reports by dismissing, removing the comment, or restricting its actual author, with the same privilege, session, lock-order, idempotency and private-audit safeguards as existing report handling. Document the exact safe operator workflow. No staff key in app/public website; no automatic resolving of existing reports. Account deletion must erase the reporter's records and sent comments; other reporters retain only appropriate target-erased status, not stale private target data.

## 2. Public support URL

Serve English Kiko support at `https://dmbxaalmrqnypjprlwbx.supabase.co/functions/v1/privacy/support`, using the existing anonymous, no-store legal endpoint. Provide the chosen `yhxy@kiko.com`, how to report/block/recover/delete, wallet/AI help, and canonical Terms/Privacy links; no invented entity/address, fabricated response SLA or form collecting private information. Plain text is intentionally consistent with the existing Supabase default-domain legal route. Preserve both existing legal bodies and their routes byte-for-byte. Store this URL in existing private.support_settings so Help & Support shows Support website. Verify GET/HEAD, unknown404/write405, native link and deployed sources.

## 3. Email closure

User selects `yhxy@kiko.com` as the real test recipient. Inspect current recovery request/callback/reset implementation, public DNS and authorized company Supabase Auth configuration, then issue the normal recovery email for an owned disposable account if needed. Do not reset another existing account, fabricate delivery, create SMTP credentials, use third-party throwaway inboxes, or persist passwords/tokens. Receipt/link possession must be confirmed by the user or their authorized inbox; API acceptance alone is not delivery. If custom SMTP/domain access is missing, finish the recoverable engineering work and state precisely the required external credential/access instead of claiming this item closed.

## Scope rulings

2026-12-04 user update: first yhxy receipt was confirmed; user then selected2350398216@qq.com and confirmed receipt/click but no password fields. User explicitly accepted that level and ended further reset testing. Respect this email acceptance boundary; full reset/new login remains unverified. Both owned temporary email identities are removed through normal account deletion, not retained as content users.

Implementation approach is an engineering decision within the user's already-authorized three findings; no additional product approval is required. Use current checkout/unborn codex branch and hash manifests rather than create a commit to make worktrees possible. Separate independent support/recovery/safety work under dispatching-parallel-agents; root exclusively owns cloud mutations, full native tests and UI. Keep brief RED/GREEN evidence and one integrated review; no extra feature redesign.
