# AI companion implementation evidence

Date: 2026-12-07. Root: `/Users/shangbao666/Desktop/Project/Kiko`.

## Source and validation

- `baseline-source.tar.gz` / `baseline-source-sha256.json`: pre-change snapshot, 199 source/config files; repository has no HEAD.
- `source-sha256.json`: final current-source manifest (generated at handover).
- `static-checks.json`: 103 Swift grammar parses, 85 app + 18 test membership, 3 plists, 30 asset JSON, 1 launch XML, 6 gallery input hashes; no native build/run.
- `node-tests.txt`: final 35/35 Node tests, no failures/skips.
- `cloud-verification.json`: 5 successful rollback SQL suites, disposable positive HTTP result, retained inventory, unchanged 8-SKU readback, actual migration versions and warning-level advisor coverage.
- `edge-readback.json`: companion v2 and privacy v8; 8 returned runtime files equal local UTF8 bytes.
- `public-http.json`: public privacy/terms/support200, anonymous companion401, importer GET/POST410, public original-photo path400.

## Review and one fix pass

The final independent reviewer found no Critical findings, four Important findings and one Minor audio-link finding. The main agent treated audio-link expiry as Important because it interrupts playback. One fix pass addressed:

1. Deleted memories could be reintroduced through old recent-chat pairs. Added memory_context_since cutoff; actual SQL RED then GREEN preserves visible history while removing old model context.
2. Not now → Account → choose character → enable sharing did not restore a chat root. Added explicit route decision; XCTest authored and grammar-checked, not executed.
3. Photo retry kept an ID but could change conversation_id. Immutable purchase/store now keeps original payload; native store contract authored but not run.
4. Conversations older than100 had no list continuation. Added server cursor, client Load more and ownership-checked direct opening; actual SQL RED then GREEN with105 chats.
5. Saved audio links expired after5min. Every playback now obtains a fresh owner-checked link; Node check passes, SQL verifies owned access/peer denial/deleted-chat denial; runtime native playback not exercised.

Additional same-pass fixes fence overlapping reads, remove abandoned temporary audio at startup, clear images on logout, and show a playback failure rather than silently fail. No second final review was requested. Published legal regression expectations were updated from travel v1.2 to companion v2.0; five initial expected mismatches were resolved, and support's public policy links were restored. Final12/12 legal cases pass.

## Positive HTTP scope

`scripts/verify_companion_http.py` ran against one disposable account and synthetic1second AAC recording. It verified a live SiliconFlow reply, saved result, exact retry,5Diamond charge, matched gallery, actual11Diamond photo and18Diamond bundle, private JPEG download, signed upload, private recording playback, report, chat deletion and accepted account deletion. Test credits belonged only to that disposable account. Final readback confirms its profile and audio objects are gone; a deletion safety horizon can still remain after purging.

Positive HTTP ran with companion v1. Final v2 deltas have Node/SQL and exact cloud-source checks; no new full positive or native UI run is claimed. Original11profiles and Alex475Diamonds/0reserved remain, with no new gift to Alex or purchase.

## Constraints and tool recoveries

- UIKit / Swift5 / iOS16 / com.kiko.app / Automatic signing unchanged; no build, Simulator, XCTest, archive, payment, submission, Git commit or push.
- Existing WalletPayments,8SKU config, AccountAPI, AccountStore and AppConfiguration hashes equal baseline. New current root is CompanionCoordinator; travel data remains stored.
- Current10Companion Swift files replace the earlier progress note's count11; 8new native test methods exist but were not executed.
- All3advisor categories completed at warning threshold. Two existing security warnings retained with source links in handover; no full security/performance audit claimed.
- Migration wrapper parse first matched prose instead of the data line; no file write occurred. Anchored parsing then synchronized all6actual versions. An attempted read used nonexistent commerce.sql/WalletStoreKit.swift paths; rg located actual migration/WalletPayments files. These are tooling errors, not product failures.
- A first gallery upload left one unused private Luna PNG. Active catalog references6JPEGs, each present in private Storage; unused file is not exposed or charged for. Ephemeral importer is closed410.
- No passwords, API keys, session tokens or upload capabilities are stored in these records.
