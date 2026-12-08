# Loading experience optimization — 2026-12-04

## Design and scope

User requests smoother interface loading with no user-local cache. Preserve English UIKit/Swift5/iOS16, original prototype layout, server-authoritative data and existing session/visibility/block/purchase guards. Continue authorized native verification; no backend/data/economy/signing changes, no commit/push. Use the current task folder for evidence.

Approaches considered: keeping prior pages in a cache would reduce network waits but conflicts with the explicit requirement; a cosmetic delay would only add waiting. Chosen engineering approach: actual live requests with lightweight layout-matched placeholders, avoid duplicate in-flight work, decode/downsample images off the main thread, avoid emptying an already displayed same-image view on a redundant render, and show actual video buffering state. This is the builder's implementation choice within the user's requested optimization; no new product behavior or services.

No NSCache/image cache pool, disk media/list database or UserDefaults content cache. Existing screen contents are UI state only; fresh screen/API reloads still request the server. All API/image sessions remain ephemeral, URLCache disabled and requests explicitly no-store. Upload working files remain temporary existing preparation files, outside browsing-cache scope.

## Execution

- [x] Read entry/model/render/image/video/list flows and identify unnecessary clearing/reloads and missing initial placeholders.
- [x] Add meaningful regressions for same-view image request coalescing, cancelled/late responses, retry and independent-view/no-store behavior; feed duplicate reset coalescing must still refetch after completion and cancel when query changes. Seven tests produced seven expected RED assertions before implementation.
- [x] Update shared RemoteImageView in CommunityUI: bounded background thumbnail decoding, in-flight/current-view duplicate guard, cancellation generation, subtle fade and progress, no persistence.
- [x] Update feed model/UI and shared social list loading presentation: original card/row proportions, no simulated content, keep pull-to-refresh alive until response, avoid full cell redraw on pagination start. Coalesce only identical active first-page requests, never completed responses.
- [x] Add video poster until first frame and actual buffering/error indicators; stop observers/progress on pause, departure, teardown and logout. Preserve gated play and no background audio.
- [x] Static/project checks, focused GREEN then one full native regression; actual installed UI checked Home/Following, Me, Saved, News and video playback/pause/return. Prior blacklist live acceptance retained; no new blacklist mutation required. Reduced-motion handling inspected in source, not toggled in Simulator.
- [x] Bind source/build/installed identity, document results and preserve current account/content/wallet. No payment/AI spend, backend mutation or temporary account creation in this objective.

## Concrete initial evidence

- APITransport and RemoteImageView already use ephemeral sessions with nil URLCache; maintain this.
- RemoteImageView unconditionally cancels, blanks image and restarts on each load, and UIImage decoding occurs on the main actor.
- Feed render always reloads all cells and ends refresh immediately, including when pagination just starts. Feed reload cancels an identical active reset.
- Shared social lists show only Loading text with no structured initial visual state. Their existing server authorization and on-appearance refresh must remain.
- Video uses readiness observation but no poster/first-frame or subsequent buffering presentation. PhotoGallery already avoids rebuilding an unchanged URL array; preserve it.

## Verification progress

- RED native exit65: seven cases executed, seven expected assertion failures (duplicate image/feed requests, same-image blanking, full image decode and missing explicit image no-store header).
- Focused GREEN exit0:15cases/0failures (seven new + eight existing CommunityFlow). Afterwards opacity animation was changed to avoid transition snapshots retaining an old image during reuse, player failure pause guarded against redundant KVO changes, and category row reload made defensive. Final full regression covers this exact later snapshot.
- Final full01 native regression exit0:172 tests/0failures, TEST SUCCEEDED. Source freeze189files/ten changed files was recorded during full01 build, then rehashed after UI acceptance:189/189 unchanged. Built and installed app bundles:49/49 exact. Business runtime sample matches UUID51D6690C-EED1-3A63-A4DA-8CE15102D5A1. Test bundle UUID is artifact evidence only, not UI test-runtime sampling.
- Read-only independent review:Critical0/Important0; no source/cloud/build/UI writes by reviewer. Actual native Home/Saved skeleton→real cover transition, Me475/3friends, Newsavatar progress→loaded, video playing→paused with no spinner and return were observed. Only paused-video screenshot persisted; other captures were tool-inline observations. No FPS, launch-time or controlled weak-network measurements claimed.
- Apple primary docs consulted: [ImageIO thumbnails](https://developer.apple.com/documentation/imageio/cgimagesourcecreatethumbnailatindex(_:_:_:)) and [AVPlayer observable playback state](https://developer.apple.com/documentation/avfoundation/avplayer/timecontrolstatus-swift.property). Existing Swift5/nonisolated-default/targeted-concurrency settings preserved.
