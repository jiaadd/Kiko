# Module 4: Wallet and StoreKit 1

## Authority and scope
Continue approved module development. Spec: docs/钻石充值与消费规则.md + config/commerce/*.json + original 我的钱包-充值.png. User on 2026-12-03 says Apple ID is configured later; use existing product identifiers now and prepare a later system purchase-sheet acceptance. No repeated approval gate. Real financial grants always require Apple verification.

## Global Constraints
- Work only in /Users/shangbao666/Desktop/Project/Kiko. UIKit / Swift 5 / iOS 16 / com.kiko.app / English. Preserve password recovery and existing account/community/social behavior. No commits, pushes, worktrees or deletion of scratch (unborn repository).
- No iOS build/typecheck/test execution/run/simulator. Swift frontend parse, project/resource parsing, JS syntax and SQL AST only. Test source may be written first but is not a RED/GREEN execution claim. Cloud changes limited to reviewed DDL/function deployment/readback and negative anonymous/malformed probes; no test users, emails, media, purchases or wallet credits.
- Supabase company link_6b0403d58eec81918317c6345bfbca37 / project dmbxaalmrqnypjprlwbx only. No secret material in app, output or Git. Do not reread original source TXT.
- Preserve exact 8 product IDs, USD reference prices and quantities in config/commerce/diamond-products.json. SKProductsRequest is the sole actual localized price source. Quantity is 1; invalid/unreturned products cannot be purchased or show a made-up price. No new gifts/backpack/live/call charges.
- Existing private.wallets / diamond_ledger / checkins remain the only balance authority. No phone business persistence. Pending transactions remain in Apple's system queue. Active-user identity and screen tasks are generation guarded; unfinished older-account purchases can credit only their server order owner and cannot expose that owner's data.
- Register one StoreKit 1 transaction observer at app startup, outside wallet screens. Create a server order snapshot before addPayment. applicationUsername is the server order UUID. Finalize successful StoreKit transactions only after server confirms idempotent credit or a verified revoked result. Transient/unverified failures remain unfinished for retry; cancellation/failure is finished without credit.
- Apple numeric App ID and In-App Purchase signing credentials are deployment secrets supplied later. Missing credentials do not prevent product loading/order creation/system sheet code; verification returns retryable unavailable, never unverified credit. No claimed successful purchase/sheet without running acceptance.
- Follow original wallet artwork/layout: sky top, centered Recharge and blue circular back; cyan/cream balance card, original static diamond illustration; cream horizontal package rows with icon/amount/localized price/gradient GET; black bottom Continue for selected package. Native interactive controls, no whole-screen screenshots. Child wallet/history hide tab bar. Preserve current check-in and add an actual reset countdown anchored to server time when available.

## Design decisions
- Server-generated order UUID doubles as signed appAccountToken, snapshotting product/catalog/diamonds before payment. Repeated begin_order with the same client UUID is idempotent and must match product. Orders never expire a deferred Apple purchase. Apple transaction ID is globally unique.
- Separate commerce Edge endpoint uses real Auth getUser plus live DB session checks; server-only RPCs, private tables with RLS/no client grants. Client accepts no price/diamonds/owner proof fields. Apple direct Server API + Apple official pinned SignedDataVerifier, pinned root certificates, environment/bundle/type/quantity/product/token/transaction/revocation checks. Production first, sandbox fallback only on exact transaction-not-found and explicit server sandbox switch. No arbitrary URL/environment trust from callers.
- Signed Server Notifications V2 support ONE_TIME_CHARGE, REFUND and REFUND_REVERSED, with verified nested payload and deduplication. Other types acknowledged without granting. Refunds remove available diamonds; spent/reserved shortfall becomes nonnegative refund debt, absorbed by future positive wallet inflows including check-ins/releases/purchases. Keep available/reserved nonnegative and do not edit legacy applied migrations.
- History uses opaque server timestamp + event_key cursor, no rounded Date pagination. Return only current user's ledger. Explain reserve/commit/release separately. New purchase/refund kinds extend ledger check without adding columns that break existing INSERT VALUES.

## Frozen native/API interface
POST /functions/v1/commerce with apikey + user Bearer, JSON no-store:
- {action:"snapshot"} -> {wallet: CommunityWallet including refund_debt/server_time/next_reset_at, catalog_version, products:[{product_id,diamonds}], verification_ready:Bool}. Readiness is diagnostic, not native sheet gating.
- {action:"begin_order",request_id:UUID,product_id:String} -> {order_id:UUID,app_account_token:UUID,product_id,diamonds,catalog_version}. Stable per user/request UUID; no grants.
- {action:"verify_transaction",transaction_id:digits String} -> {transaction_id,finish_transaction:true,outcome:"credited"|"already_credited"|"credited_elsewhere"|"revoked",wallet:CommunityWallet?}. wallet only when requester is owner; credited_elsewhere has no identity/amount/wallet. Errors have code/message and never authorize finish. Native shows generic confirmation pending with retry; never client credits.
- {action:"history",cursor?:{timestamp:String,event_key:String},limit?:1...20} -> {items:[{event_key,kind,amount,created_at}],next_cursor?:{timestamp,event_key}}.
- /functions/v1/commerce-notifications accepts only signedPayload, authenticates Apple's signature rather than user JWT. It shares the same settlement/transaction dedupe code.

## Execution tasks
### Task 1: Commerce backend
- Own supabase/functions/commerce*, new migration, supabase/tests/commerce*, docs/wallet-api.md, docs/apple-commerce-setup.md. Do not edit existing applied migrations or native files.
- Read existing wallet/session/Realtime triggers and current Supabase docs; pinned CLI migration new creates filename. Reuse proven key resolution and Auth checks. Implement frozen API, order/catalog/transaction/notification tables, ledger/refund synchronization and service-only ACLs. Document all actual environment names and how to configure later, with no secret values.
- Meaningful regression source first: duplicate/replayed transactions, swapped signed tokens/products/quantity/env, different current user, response loss, refund/reversal ordering, key absence, anonymous/forged internal fields. No test-body execution. Check JS syntax/SQL AST, preserve hashes of applied migrations. Give actual checks and limitations in task report. Do not deploy cloud or write shared planning files. Do not spawn agents.
- Pin npm deps and transitive lock using current supported Deno tooling; no import of unversioned URLs. Official Apple certificate public bytes may be embedded unchanged with source/hash.

### Task 2: Native StoreKit wallet
- Own new Kiko/Features/Wallet/*, KikoTests/Wallet*, AppCoordinator integration, CommunityTabBarController and CommunityMeViewController routes, minimal CommunityWallet model extension, project generator/checker resource updates as needed. Do not edit backend or shared planning files.
- Consume frozen API, current syntax/patterns and server implementation. App-lifetime observer, single serialized verification per transaction, account-generation cancellation, bounded retry/backoff/foreground/manual retry. Preserve queue across screens/logout without persistent business cache. Multiple product requests must resolve/cancel safely, missing IDs explicit unavailable, currency NumberFormatter using SKProduct.priceLocale, no fixed USD UI fallback.
- Build real prototype Recharge with selection GET and Continue (one actual purchase action per selection), balance/reserved/debt, loading/retry/empty/pending/deferred/canceled/failure/success states, History child, actual refresh and check-in reset countdown. No pretend StoreKit success. Realtime wallet hints refresh visible screen; confirmation can refresh Me and wallet. No gift claims.
- Use original wallet PNG unchanged as named module asset and draw only static diamond crops. View image before using. Responsive stack/scroll/dynamic fonts and safe-area button; no 780-point pixel layout.
- Regression source first for duplicate notification/in-flight verification/late callbacks/logout/old user/finish contract/opaque pagination. Parse only; do not build/typecheck/run tests. Regenerate project with existing Ruby script and check references. Report actual checks.

### Task 3: Root integration, review, deploy and record
- Verify frozen contracts and all source identities, whole-module independent final review, repair scoped findings. Root owns documentation/config status and planning summary. Deploy reviewed migration and Edge functions to approved Kiko project; read back ACL/RLS/version/source/counters; negative boundary probes only. Preserve source digest evidence.
- Update README/rules/module 4 record to distinguish implemented source/backend vs Apple setup and unrun native/sandbox acceptance. Explicit pending Apple ID/keys/new product availability remain later by user instruction.

## Completion checklist
- [x] Task 1 backend and scoped review
- [x] Task 2 native and scoped review (receipt-anchored check-in clock fix rereviewed)
- [x] Whole-module review / fixes (F1/M1–M4 all closed in single scoped final rereview)
- [x] DDL/functions deploy + readback + negative probes (migration20261203042413, both functions v1 ACTIVE,12/12)
- [x] Final static checks, manifests, docs and next module status (Apple/native acceptance pending; AI next automatically)
