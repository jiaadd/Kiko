# Blacklist follow-up — 2026-12-04

User asks to verify that blocked users appear in the blacklist. Continue existing authorized native/runtime verification on company Kiko only; preserve Alex/personas/friendships/balances/signing and current installed165-test build. No broad rebuild or unrelated changes.

- [x] Trace profile/chat Block → SocialService block → hosted social RPC, and Settings Blacklist → blocked page → current-owner server query → Unblock → refresh.
- [x] Create one isolated temporary QA target through normal signup, record original current-account blacklist/friend/wallet state; no existing peer relation changes.
- [x] Execute actual block, confirm current-account API and native Blacklist show the same target; leave/reenter to verify persistence; unblock and verify removal.
- [x] Remove only owned QA target through normal account deletion; verify native/hosted list restored and current-user financial/friend state preserved; revoke only agent HTTP session.

Static findings: blocked SQL explicitly lists own `user_blocks` independently of normal visibility exclusions, preventing the blocked person being filtered out of their owner's management list. List refetches on appearance/foreground and after successful unblock. Profile and chat action wait for server success before returning. No issue established yet; verify runtime before claiming success.

## Actual result

PASS. On the existing installed Kiko, Alex opened temporary Blacklist QA's profile via Followers, then Profile options → Block. The server acknowledged and returned to Followers without the blocked target. Me → Settings → Blacklist displayed Blacklist QA and Unblock. Leaving to Settings and reopening Blacklist still displayed the row. Normal authenticated social API independently returned that exact target once (HTTP200); blocked profile and conversation_open both returned404, while the other user's own blacklist stayed empty.

Actual native Unblock disabled its button while pending, then removed the row. Leaving/reentering still showed `Nothing here yet`. Normal authenticated API returned an empty list and target profile was accessible again (HTTP200). Test relationship was not restored automatically. No source change or rebuild was needed.

Evidence folder `blacklist-check/`: `before.json`, `blocked.json`, `unblocked.json`, `blocked-reentered.png`, `unblocked-reentered.png`, `state-restored.json`, `revision.json`, cloud issues/cleanup and session-cleanup receipts. All189 app/backend source hashes unchanged against latest165-test revision;49 installed files unchanged. This check executed live native and hosted flows, not a new XCTest run.

QA deletion accepted and minute worker physically purged it: Auth/sessions/profile/block links/Storage all0, deletion phase `purged` (existing late-upload safety window means not yet `finished`). Only the owned temporary account was removed. Alex remains475available/0reserved,3followers/3following/3friends; blacklist restored to original0. Agent-only HTTP session locally revoked204; native login retained. Two existing project warnings unchanged; no schema/deployment/signing/catalog edits.
