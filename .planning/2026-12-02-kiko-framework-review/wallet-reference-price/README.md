# Wallet configured price follow-up — 2026-12-04

## Scope and cause

User asks to reference HiHey A-face recharge and supplies the same original seven product IDs plus the existing added tier. The provided catalog prices exist; previous wording “no prices” was inaccurate. Existing Kiko snapshot omits private.commerce_catalog.reference_usd, WalletProduct drops configured price, and UI disables every catalog item/Continue when Apple product metadata is absent. HiHey A-face displays configured USD first, prefers Apple localized metadata, allows catalog selection, and resolves one actual SKProduct on Continue before normal payment. HiHey is read-only; its existing unrelated modified/untracked files are preserved.

## Concrete design

- Preserve eight IDs, configured USD prices, previously authorized Kiko diamond economy and StoreKit1 consumable quantity1. Added tier is com.kiko.app.diamonds.1499 /14.99USD/2100diamonds. Do not copy HiHey product/account/bundle/financial identities.
- Add reference_usd to live snapshot products through a service-only RPC wrapper over unchanged commerce_action. No catalog, wallet, order, ledger or verifier mutation, no new client table permissions. Existing live-session/strict-field/action checks execute first.
- Native optional referenceUSD decodes from server, displays configured US$ while awaiting Apple. Actual localized Apple price takes priority. Missing reference data never invents an amount.
- Valid catalog selection/Continue works while metadata is absent. Click resolves selected actual SKProduct, then follows existing matching order/applicationUsername/server-verified credit/finish. Empty/error lookup shows retry after click; no order/payment/credit without an actual product. Keep cancellation/logout/pending/device-restriction guards and selected price through refresh.
- Retained Alex/current login/Saved/content/balances unchanged; no new grant/payment/account creation. Run authorized focused regressions RED/GREEN plus full native regression and narrow actual recharge UI, root-owned only. No real financial confirmation; previous Apple popup acceptance remains.

## Acceptance checklist

- [x] Price/fallback/selection/selected lookup/cancellation native regressions fail before fix and pass after.
- [x] SQL wrapper projection, forwarding, ACL, unauthenticated denial tests; reviewed additive migration deployed as `20261204071255_wallet_catalog_reference_prices.sql`.
- [x] Live eight exact configured IDs/prices/amounts, normal snapshot includes reference USD; retained wallet unchanged.
- [x] Native displays eight prices including14.99, selection/Continue enabled without Apple metadata, no blanket unavailable labels.
- [x] Source/build/installed identity, test count and independent review recorded. Dated delivery supersedes earlier unavailable presentation.

## Executed verification

- `native-red.log`: seven focused cases produced 12 expected failed assertions against the previous implementation. `native-tests01.log`: final full run executed 165 tests, zero failures, `TEST SUCCEEDED`, exit0. Result bundle `/tmp/kiko-wallet-price-20261204-tests01.xcresult`.
- `sql-red.log`: old snapshot lacks configured prices as expected. `sql-green.log`: nine checks, zero failures for projection/order/wallet preservation, action/identity/payload forwarding, session denial and private/service permissions. `sql-regression.log` retains an earlier harness path error and is not passing evidence.
- `snapshot-before.json`, `snapshot-after.json`, `catalog-reference-checks.json`: hosted normal commerce API now returns all eight exact configured prices/IDs/diamond amounts. `financial-state-check.json`: available475/reserved0 before and after; financial fields unchanged. Server time changes normally and is excluded from balance comparison.
- `cloud-apply.json`, `cloud-migrations.json`, `cloud-acl.json`: migration success/readback; authenticated/anon cannot execute public commerce RPC, only service_role; service_role cannot execute the private legacy function; client has no catalog SELECT grant. `cloud-issues.json`: all check categories complete, two existing warnings (leaked-password protection and social event session RPC), no new commerce finding.
- Actual Simulator UI opened Me → Recharge: all eight US$ labels present, first tier selected and Continue enabled. Selecting 2100Diamonds changed selection to US$14.99. No blanket unavailable labels. `recharge-prices.png` captures the resulting screen; AX observed all eight entries although the screenshot viewport shows only the upper cards. Continue/payment confirmation was not pressed in this UI check.
- `source-final.json`, `bundle-final.json`, `runtime-sample.txt` bind this follow-up to its source, installed app and running business UUID. Native business UUID `21F585DD-640C-3078-8689-6250B7D6BD18`; built test UUID `C3492D7B-DDD9-3D92-8DF4-F7E6377572AA`. Runtime UI sample attests business load only, not test-bundle runtime loading.
- `independent-review.md`: zero Critical or Important findings; no production edits requested after final verification.

This fixes configured-price display and the purchase entry. The previous user-accepted isolated Apple login prompt remains accepted; this follow-up does not claim a new formal-SKU purchase, settlement or credit.
