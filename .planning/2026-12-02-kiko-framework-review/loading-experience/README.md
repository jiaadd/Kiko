# Loading optimization evidence — 2026-12-04

Scope: current Kiko UIKit app; user requests smoother loading and no local user-content cache. Plan: `../loading-experience-plan.md`. Source basis: `../wallet-reference-price/source-final.json` (165-test revision). No backend, signing, account/content/economy changes, new service, commit or push.

## Changes

- Card/row skeletons for genuinely pending initial loads; images show progress and a short fade. Reduce Motion disables the pulse/fade in source.
- RemoteImageView coalesces only a duplicate URL currently displayed or loading in that same view; cleared and independent views fetch again. No global image pool or persistence. HTTP/image sessions remain ephemeral with URLCache disabled; image requests explicitly use no-store. Background bounded thumbnail decoding avoids full-resolution decoding on the main actor.
- Identical pending first-page feed requests coalesce; completed reloads fetch the server again. Avoid cell recreation at pagination start and keep refresh indicators until completion.
- News updates category rows without repeatedly rebuilding all chat avatars. Initial/continuing list requests have distinct structured loading presentation.
- Video poster stays until first rendered frame; actual player loading/buffering state, failure/retry and observer teardown remain tied to visibility/playback permission. No app-managed video cache.

## Verification

| Gate | Actual result | Evidence |
| --- | --- | --- |
| RED before behavior changes | 7 cases, 7 expected assertion failures, exit65 | native-red.log |
| Focused GREEN | 15 cases / 0 failures, exit0 | native-green.log |
| Final native full regression | 172 cases / 0 failures, TEST SUCCEEDED, exit0 | native-full01.log; /tmp/kiko-loading-20261204-full01.xcresult |
| Static/project | Swift parse and project checker passed;69app/16test Swift members | final full build also compiled exact snapshot |
| Independent review | Critical0 / Important0 | independent-review.md |
| Source identity | 189/189 frozen files unchanged; exactly ten changed from165 revision | source-freeze.json; source-final.json |
| Built/installed identity | 49/49 files hash-equal | bundle-final.json |
| UI business process | PID70510 loaded businessUUID51D6690C-EED1-3A63-A4DA-8CE15102D5A1 | runtime-sample.txt |

Test artifactUUIDAE30A3D6-B1C7-352C-89F6-E2BCE1535C85 is not a claim that the test bundle was loaded in the business UI sampling process. Source freeze was recorded during full01 build and independently rehashed after all UI work; no subsequent source edits.

## Actual native UI

iPhone17Pro / iOS26 Simulator, installed current build, existing Alex login retained:

- Home/Following: Loading travel moments and neutral cards followed by three actual covers (Alps/Paris/Bali); returning to Home reissued loading, then actual content.
- Me: avatar/cover and posts loaded,475diamonds/3friends visible. Saved first showed layout-matched placeholders, then six real saved works with covers.
- News: existing category/conversation rows remained visible, avatar progress changed to actual Maya/Camille images; no persistent loading indicator after return.
- Video: authenticated initial loading completed to actual Alps playback and normal controls. Pause changed to Play and removed any loading indicator; previous return to feed observed. Persisted screenshot: `video-paused.png`.

Home/Saved/News captures were observed inline in CUA, not exported as separate files. No new posts, likes, comments, gifts, purchases, AI calls or QA accounts were created for this objective. No agent HTTP auth session was opened. Retained user login and managed personas were preserved.

## Boundaries

No launch-time/FPS benchmark, real-device camera/player performance, or controlled weak-network simulation. Request waiting time still depends on network/server. This verifies improved request/render/loading behavior, not a measured network speedup. Current visible UI objects and platform playback buffers are transient runtime state; no app-managed local content cache/database was added.
