# Feedback acceptance — 2026-12-08

Scope: Home like stability, four topic feeds, Avery's own Trend, typed call history, then the user's added chat-refresh report. Latest instruction holds final installation; the new chat revision was tested on an owned simulator.

## Results

- `native03-summary.json`: 163 passed, 0 failed/skipped. `chat-red.log` first reproduced loss of visible history and a redundant avatar load. `native01` found a genuine pending-call guard bug; `native02` passed161 before the later chat change.
- `edge-tests.json`:11 social handler tests via Node Deno.test shim. `sql-tests.json`:16 actual transaction/rollback checks. Migration `20261208054834_social_call_history.sql`, social Edge v4 entrypoint roundtrip matched local source.
- UI03 `test01ContentAndLikes` passed four topic navigation, retained like position through realtime and three own Trend thumbnails. UI05 `test02CallHistory` passed audio/video cancellation, actual Chinese camera Allow, 45-second no-answer and app relaunch persistence. Final `chat-ui02` passed actual independent-account incoming/send/read/draft/keyboard/position plus audio/video/history on the later revision.17 selected screenshots are under `screenshots/`.
- Earlier UI fixtures did fail: localized permission handling (UI02/03), launch helper accidentally opening Training (UI04). Chat UI01 executed zero tests due to relocated __TESTROOT__; do not count it. Chat UI02 used a private xctestrun beside Products and executed one real passing case. Private credentials/raw result removed after sanitized export.
- Three authorized licensed image posts went through normal prepare/upload/submit/moderation, each reserve99 + commit99. `financial-readback.json` proves500→203 and zero reserved. All four topics have a post. Manifest records exact source hashes/attribution. Import function closed with HTTP410 and the short-lived owner session logged out locally.
- `final-hosted-readback.json`:22 retained Auth/Profile rows, other balances and all profile hashes preserved; five genuine Avery call attempts, including video canceled and voice no-answer. Two disposable QA users/messages purged; deletion safety scanning remains until its recorded safety_until.
- `source-after.json`:132 canonical source/config/resource files; ten intended changes from the preceding runtime snapshot. Original project and signing restored byte-for-byte; only normal Kiko scheme remains.
- Normal build passed. `artifact-verification.json` and manifests: all16 normal-build/actual QA-installed files identical, including business debug dylib. The original user installation's16 hashes stayed unchanged after the instruction to hold installation. No claim of loading the final artifact on the original device.
- Artifact: `/Users/shangbao666/Desktop/Project/Kiko/build/acceptance-20261208/Kiko.app`, Simulator Debug only. **Do not install unless the user later requests it.** Temporary owned simulators and new private credentials removed; other projects' simulators untouched. No commit/push/archive/release.

The agreed call interface/permission/preview scope is retained; no connected state or duration was fabricated. No persistent user-content cache was added. Historical result bundles describe their specific snapshots; they do not imply a fresh full-product or physical-device certification.
