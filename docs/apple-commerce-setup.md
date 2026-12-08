# Apple commerce deployment setup (pending credentials)

No verified numeric Apple App ID or signing credentials have been supplied. `config/commerce/diamond-products.json` contains an unverified historical `app_id`; it is deliberately NOT used for verification. Existing eight IDs/diamond amounts/USD reference prices are snapshotted unchanged into the new migration. Actual localized price and product availability come solely from SKProductsRequest. Confirm all eight consumables belong to `com.kiko.app` in App Store Connect before purchase acceptance.

## 2026-12-04 — HiHey A-face catalog presentation

Configured catalog prices do exist. Snapshot now includes `reference_usd` strings from the existing private catalog through migration20261204071255. The screen displays those values explicitly as US$, prefers actual Apple-localized price, and keeps catalog selection/Continue available while metadata loads. Continue resolves the selected actual SKProduct before any server order/payment. This supersedes the earlier UI behavior that disabled the entire catalog on an empty Apple response; StoreKit verification and purchase acceptance remain unchanged. Original seven IDs and the existing added14.99/2100 tier are preserved.

## 2026-12-04 — 充值弹窗验收通过

用户本次明确以“能够拉起系统账号/密码弹窗”为通过标准，已按该范围验收通过。

- 在现有 iPhone 17 Pro / iOS 26 模拟器实际编译、安装并运行隔离临时测试包，Bundle ID `im.seex.sao2`，商品 ID `neiku_30`。
- 复用与正式项目字节一致的 `WalletStoreKit` 适配器；未启用 `.storekit` 本地商品配置。Apple 返回1个商品，名称“30元平台充值卡”，本次地区价格 `$4.99`。
- 点击购买后出现苹果系统“登录Apple账户”弹窗，包含账号、密码、取消和确认控件；已通过CUA实际观察。随后按用户授权提交沙盒账号，队列记录 `purchasing` 后返回 `failed`，没有成功交易或到账记录。本轮通过项是系统购买弹窗，不将其扩展为服务器验单或正式8档充值到账通过。
- 未修改正式 `com.kiko.app`、8档商品表、服务端或签名设置。106个正式源码/配置/工程文件与测试前哈希一致。临时测试包已卸载，原Kiko保留；账号密码没有写入工程或验收证据。

证据：`.planning/2026-12-02-kiko-framework-review/iap-sandbox-evidence/acceptance.json`、`probe-events.json`、`probe-build.log`、`probe-identity.json`。临时诊断Scene源码单独保存于该证据目录，未加入正式target。下方Apple服务端凭据清单仍是独立的后续配置项。

## Environment names (values are never stored here)

Existing backend: `SUPABASE_URL`, modern JSON maps `SUPABASE_PUBLISHABLE_KEYS` and `SUPABASE_SECRET_KEYS` (`default` entries), or legacy `SUPABASE_ANON_KEY` and `SUPABASE_SERVICE_ROLE_KEY`. An invalid present modern map fails closed rather than silently falling back. Client key may be publishable or configured legacy anon; never ship service credentials.

Later configure Edge secrets in the authorized project `dmbxaalmrqnypjprlwbx`:

- `APPLE_APP_ID`: actual numeric App Store Connect Apple ID, positive safe integer; never infer from the historical JSON.
- `APPLE_IAP_KEY_ID`: In-App Purchase signing key ID.
- `APPLE_IAP_ISSUER_ID`: App Store Connect issuer UUID.
- `APPLE_IAP_PRIVATE_KEY`: Apple In-App Purchase `.p8` signing key, PEM (literal newlines or escaped `\n` supported).
- `APPLE_ALLOW_SANDBOX`: default disabled; exact `true` enables the narrowly scoped Sandbox lookup and signed notification verifier.

Absent Apple settings leave snapshot/order endpoints usable and `verification_ready:false`; verify/notifications fail 503 with no grants. Readiness indicates presence/format, not proven key validity. Invalid credentials still fail closed.

## Deployed source, Apple configuration still pending

Reviewed `commerce_wallet` migration applied as20261203042413; both functions deployed v1 ACTIVE on2026-12-03. They use `verify_jwt=false`: commerce validates getUser/session itself; notifications validates Apple JWS. Entry points are `supabase/functions/commerce/index.js` and `supabase/functions/commerce-notifications/index.js`. Root configured `supabase/config.toml`. Each function owns `deno.json` and `deno.lock`; notifications bundles sibling commerce sources. Returned JS/config sources exactly match local input; platform readback does not include lockfiles. Dependency is `npm:@apple/app-store-server-library@3.1.0`; both Deno v5-format locks pin all transitives. Generated via Deno2.9.6 `cache --no-check`, without lifecycle scripts, tests or typechecking.

Configure App Store Server Notifications V2 production and sandbox URLs to the notifications function after deployment. Do not require the app's JWT on Apple callbacks. Do not disable Apple online certificate checks. No arbitrary upstream URLs are accepted.

## Certificate provenance

Official sources: [Apple PKI](https://www.apple.com/certificateauthority/), [G2](https://www.apple.com/certificateauthority/AppleRootCA-G2.cer), [G3](https://www.apple.com/certificateauthority/AppleRootCA-G3.cer). Shell fetch returned HTTP 403 on 2026-12-03. Public DER bytes were instead exported from Apple's protected macOS `/System/Library/Keychains/SystemRootCertificates.keychain`, specifically named Apple Root CA - G2 / G3, using `security find-certificate -c … -p`, then PEM→DER with openssl. No user/private keychain or private key was accessed. Unmodified DER is checked in under commerce/certificates and base64 embedded in roots.js for Edge bundling.

- G2 SHA256 `c2b9b042dd57830e7d117dac55ac8ae19407d38e41d88f3215bc3a890444a050`; self-issued Apple Root CA - G2 / Apple Certification Authority / Apple Inc. / US; 2014-04-30 18:10:09 GMT through 2039-04-30 18:10:09 GMT.
- G3 SHA256 `63343abfb89a6a03ebb57e9b3f5fa7be7c4f5c756f3017b3a8c488c3653e9179`; self-issued Apple Root CA - G3 / Apple Certification Authority / Apple Inc. / US; 2014-04-30 18:19:06 GMT through 2039-04-30 18:19:06 GMT.

References checked: [Supabase dependency isolation](https://supabase.com/docs/guides/functions/dependencies), [Supabase changelog](https://supabase.com/changelog), [official Apple server library](https://github.com/apple/app-store-server-library-node), [published 3.1.0 manifest](https://registry.npmjs.org/@apple/app-store-server-library/3.1.0). Current changelog Kotlin/Swift major alphas do not affect this JavaScript endpoint.

## Validation still required

Source review, syntax/SQL AST, lock generation, reviewed migration/function deployment, source/ACL/RLS readback and12 negative boundary probes are complete; see commerce-deployment.json. The SDK imported and handlers started for negative requests, but real signature/OCSP behavior is unverified. No typecheck, test body, DB fixture, purchase, native build/run or simulator was executed. Later controlled acceptance must establish actual StoreKit products/system sheet; deferred/canceled/account-switch/response-loss behavior; valid/invalid Apple signature and OCSP reachability; financial concurrency/refund/reversal and production/sandbox notifications. Never finish a successful native transaction on503 or unverified failure.
