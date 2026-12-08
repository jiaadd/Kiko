# Calls and wallet feedback — 2026-12-04

Scope: CallViewController, ChatViewController call actions/remark projection, Wallet feature files, and focused tests. Root owns native build/run, simulator, backend deployment, project integration, and shared planning files. No signing/catalog/bundle changes or payment attempt by this worker.

## Findings before implementation

- Existing native screenshot `native-acceptance-2026-12-04/screenshots/13-video-call.png` matches the reported dark self tile. `CallViewController.startCamera` already uses AVCapture; missing front camera/start failure explicitly renders `Camera unavailable`. It also starts the camera without waiting for the microphone permission, and asks both permissions independently.
- Existing wallet screenshot `43-wallet-description-fixed.png` shows every product without an App Store price disabled and labelled `Unavailable`. All nil prices use this label even during loading/errors; every balance refresh clears loaded StoreKit products. The screen has no `verificationReady` purchase gate.
- The accepted Apple authentication popup was an isolated `im.seex.sao2` / `neiku_30` diagnostic. Formal `com.kiko.app` and its eight SKUs were unchanged. Accepted prompt-only scope does not establish formal SKU availability or verified credit. Preserve all identifiers and actual StoreKit validation.
- Social worker supplies `SocialPerson.preferredName` as owner-only remark or public display name. Use that in owned Chat/Call presentation.
- Camera/microphone usage strings are already present; Info.plist needs no change.

## Steps

- [x] Read user workflow, assigned plan, source, screenshot evidence, and prior IAP acceptance.
- [x] Write native behavioral regression source before implementation. Native execution remains root-owned; no RED/GREEN execution claim from this worker. Temporary source-grep checks were discarded because they only mirrored implementation, not behavior.
- [x] Fix chat call placement and local preview/permission/lifecycle presentation.
- [x] Fix StoreKit loading/selection/error presentation without fabricated products/prices/credit.
- [x] Run focused source checks and Swift parse; hand off native execution to root.

## Source freeze and actual checks

- Chat now places audio/video actions together in its upper-right header; the composer retains text/send/photo controls. Chat header/options and call identity use `preferredName`.
- Self preview keeps a native gradient/silhouette when capture is absent, off, paused, or blocked. It never loads a fabricated self image or displays the former diagnostic. Actual front-camera preview is attached before serial-queue capture starts, portrait and mirrored. Video waits for both permission grants; audio requests only microphone. Persistent Settings action handles denial/restriction, alongside the initial permission alert.
- Camera start/permission completion is generation-guarded; disappear/end/background releases resources. Capture/audio interruption callbacks marshal UI work to main and reject stale session identity.
- Wallet keeps known verified prices/selection during a refresh, distinguishes loading/retry/App Store omission/restriction, and selects the first actually returned priced product. Continue still needs a real product, a matching server order, unrestricted payments, and the existing StoreKit identity check. Payment adapter still uses SKMutablePayment quantity1 and existing signed server verification/finish contract. Readiness of backend verification never gates the Apple prompt.
- New native source cases: 4 permission policy, 2 call/chat lifecycle/entry, 5 wallet selection/refresh/restriction/missing-product/late-order. These were written before the corresponding behavior edits. No native RED/GREEN execution is claimed.
- Fresh `xcrun swiftc -frontend -parse` succeeded for all six changed Swift files. Info.plist lint succeeded; scoped whitespace and hash checks succeeded. Before freeze, Info.plist, catalog JSON, WalletService, and project.pbxproj exactly matched the worker baseline. Project regeneration is root-owned afterward.
- No xcodebuild, native test execution, simulator launch, StoreKit payment, cloud change, signing edit, commit, or push by this worker.

## Next step / limits

Root adds new `CallPresentationTests.swift` membership during shared project regeneration and performs actual compilation/XCTest/UI checks. Real camera feed requires a physical device. Formal eight-SKU product availability is determined by the App Store; the historical temporary-bundle prompt is not proof for those SKUs. No verified purchase or credited balance is claimed here. Scope remains call presentation, with no RTC transport expansion.

## Reference evidence

- [Apple capture session setup](https://developer.apple.com/documentation/avfoundation/setting-up-a-capture-session): attach preview and inputs before starting; preview displays actual camera feed.
- [Apple AVCaptureSession](https://developer.apple.com/documentation/avfoundation/avcapturesession): startRunning blocks; run on a serial queue.
- [Apple original StoreKit flow](https://developer.apple.com/documentation/storekit/offering-completing-and-restoring-in-app-purchases): actual products/locales determine available prices and payment; only finish verified fulfillment.
- [Apple invalid identifiers](https://developer.apple.com/documentation/storekit/skproductsresponse/invalidproductidentifiers): unreturned products require actual App Store Connect/configuration resolution; do not substitute another bundle/product.

## Tool issues (no product effect)

- Initial combined source/skill reads exceeded output limit; reread bounded relevant files.
- First targeted rg included nonexistent `iap-sandbox/`; corrected to observed `iap-sandbox-evidence/`.
- Plan resolver was not executable; invoked its existing file through bash and resolved the assigned task successfully.

## Root native failure follow-up — 2026-12-04

Root's native run reported a failed remark-title assertion at `CallPresentationTests.swift:48`; inspected `feedback-root/native-tests02.log:833`. Both call placement checks and mode/lifecycle event assertions reached completion without reported failure. The fixture supplied a private remark but omitted `is_friend:true`. The integrated SocialPerson decoder deliberately discards remarks for nonfriends, so `Traveler` was the correct title for that malformed fixture. Added the mutual-friend field to the fixture only. Production UI and all position/event assertions are unchanged. Fresh grammar parse succeeded; this worker did not build or rerun native tests. Root owns the actual native rerun.
