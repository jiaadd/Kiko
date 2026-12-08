# Kiko StoreKit sandbox check — 2026-12-04

User explicitly authorized recharge runtime testing and confirmed supplied Apple account is a sandbox tester. Never persist or echo account credentials. Interpret supplied im.seex.sao2 as temporary test bundle ID and neiku_30 as product ID, pending actual StoreKit response. Formal app is com.kiko.app with eight existing SKUs; do not change catalog, grant Diamonds, bypass verification, modify signing/team or publish. Only primary controls Simulator.

- [x] Read actual code, project memories and Apple sandbox guidance; discover booted simulator and physical device state.
- [x] Build isolated temporary Kiko test copy using unchanged WalletStoreKit adapter and a native diagnostic screen; no .storekit file, no fabricated success.
- [x] Request supplied product, inspect actual response; if available attempt native purchase UI, authenticate only into confirmed Apple sandbox, observe callbacks.
- [x] Record exact results and environment; distinguish product/system sheet from verified credit. Preserve formal project/configuration.

Outcome: PASS under user's final explicit prompt-only criterion. Isolated build exit0; SKProductsRequest returned neiku_30, title30元平台充值卡, localized$4.99; CUA observed native Apple account/password/cancel/OK prompt. Submitted authorized sandbox login; queue purchasing→failed at09:54:50+0800. No purchased/credited claim. User explicitly accepted successful prompt as task completion and stopped further failure investigation. Captured only sanitized error codes (AMS0/100/2, LS113), no raw provider/account logs. All106formal files unchanged versus before; temporary app uninstalled and formal app retained. Evidence acceptance.json/probe-events.json/probe-identity.json/probe-build.log and saved temporary Scene. No credentials persisted. No cloud/catalog/grants/real-money actions.

Tools: XcodeBuildMCP unavailable; xcodebuild/simctl for artifact operations, CUA for UI. Booted iPhone17Pro/iOS26 BD60EEAC-9AD4-4E40-B5B3-EDF4DB996891; listed iPhone16 physical device unavailable. Local simulator or Xcode mock success is not real server verification.
