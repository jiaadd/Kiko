# Home, topics, call history and Trend feedback — 2026-12-08

Goal: fix the current UIKit climbing product from the user's actual feedback. Existing 160-test runtime certifies the earlier snapshot.

## Design and authorization

- Likes update the current card only and serialize taps per post. Community-only realtime rechecks the current server page without clearing the screen; relationship/profile invalidations retain full reauthorization. No persistent content cache.
- Typed voice/video attempt messages persist to Supabase once permissions pass. A caller can cancel; a 45-second unanswered attempt becomes missed. Never invent an answered state or duration. Existing membership, session, block, read, report and account-deletion rules apply; UUID retry is idempotent.
- Four featured topics currently have zero associated posts. Publish licensed climbing material with credits. User explicitly approved publishing three Avery posts for 297 Coins total, 500 → 203. Preserve other balances and retain normal reservation/commit ledger entries.
- Preserve UIKit/Swift5/iOS16, signing, eight SKUs and current layout. User explicitly authorized building, running Simulator, checking these four repairs and installing the updated app on 2026-12-08.
- Later user correction: chat clicks also refresh repeatedly; fix and test this too, then **hold final installation**. New chat revision is tested on an owned QA simulator, preserving the user's current installed revision.

## Steps

- [x] Investigate source and hosted metadata: whole-screen local render plus generic realtime echo; topics zero; Avery zero posts; no call persistence.
- [x] Home/card/realtime incremental updates; native artwork identity regression.
- [x] Backend call validation and transaction/security tests RED → GREEN; typed messages and native lifecycle hooks. 11 Edge tests and 16 rollback SQL checks passed.
- [x] Apply migration and Edge function social v4; hosted source matches, ACLs verified. Rollback fixtures leave 22 profiles.
- [x] Publish licensed topic/Avery material through normal upload/reservation/submit/moderation flow. Three commits of 99; 203 available, 0 reserved. Four topics each have one published post. Temporary fixed-owner import function closed (HTTP 410).
- [x] Native suite: first run found active-call sticky pending state, fixed guard; second run 161 tests, 0 failures.
- [x] Actual content/like UI case (ui03) and audio/video/cancel/45-second timeout/relaunch case (ui05) passed; five genuine call attempts persisted. Chinese camera Allow actually tapped in ui05.
- [x] Chat soft message revalidation, valid native RED → GREEN; latest163/0/0 and separate-simulator real UI chat/send/read/keyboard/call/history passed. Both temporary QA purged, 22 retained users preserved; background safety tail remains.
- [x] Restore temporary project/scheme and original signing byte-for-byte; normal build passed, 132 canonical files/10 intended changes, all16 normal-build/QA-installed files identical. Original16 installation files unchanged; final artifact held without installation per latest instruction.
- [x] Project membership, source/artifact hashes, secret scan, selected screenshots, delivery report and non-sensitive memory.

## Errors

- Multi-statement metadata SQL returned only the final statement; combined JSON query used.
- First count assumed author_id; actual schema uses user_id. Corrected before any write.
- Large combined reads exceeded output budget; narrowed subsequent reads.
- Initial inline Python plan write failed source encoding before writing files; apply_patch used instead.
- Native01 exposed an active-call button action leaving a pending UUID; fixed the production entry guard, Native02 passed all 161.
- UI02/03 call checks were blocked by the Chinese camera system prompt and a subsequent denied state; the fixture now handles both app/system alerts with an interruption monitor and resets only Kiko's simulator camera consent for that check. UI03 content/like case passed.
- UI04 fixture called app.tap during launch and accidentally opened Training; removed the launch permission helper. UI05 checks only the remaining call history case.
- Chat UI01 executed zero tests because moving xctestrun changed __TESTROOT__. Kept private xctestrun beside Products, chat-ui02 executed one actual case and passed. Raw credential-bearing result stayed private and was removed after sanitized summary/screenshots.
- Cleanup metadata SQL initially used a wrong parenthesis and assumed owner_id/status; actual inspected schema uses user_id/phase. Corrected readback confirms purged/zero QA rows. No deletion DML used.
