# Kiko dead code cleanup — 2026-12-08

User authorized removing unused code. Active product is UIKit climbing Home/Message/Me. Scope: remove unreachable legacy travel AI/trips/companion and replaced screens, unused artwork and stale tests; extract only actively shared account/legal/wallet controls without visual changes. Keep backend migrations/deployed compatibility, retained account data,8StoreKit SKUs/signing and active reporting/blocking/messaging/calls. No build/run.

## Steps
- [x] Read active entry, project membership, memory and dependency candidates.
- [x] Save recoverable source backup outside compiled project; prove deleted symbols lack active references.
- [x] Delete unreachable files and obsolete declarations/tests/resources; update Xcode references minimally.
- [x] Parse all retained Swift, check project membership/resources and unchanged build settings; review dependency closure.
- [x] Record exact deletions, checks, remaining native verification and memory.

## Evidence
before.json and dependency-analysis-before.json under dead-code/. Git has no HEAD and all project files are untracked, so preserve an external /tmp recovery archive before deletions. Do not regenerate project or commit.

## Resolved review finding
Static member-reference scan found current comments still use PrototypeUI.gradientButton. Restored original factory/control bytes from recovery archive; retained as active shared UI. Syntax parsing alone is not typechecking.

Independent review found inherited Self.caption still used by login/account intro. Restored original static caption bytes; focused re-review complete, no actionable blockers.

## Final status
Complete for authorized source/resource cleanup and static verification. 90files removed,6087net Swift lines removed,65app/16test sources remain.159native cases retained but unexecuted; no build/run. See docs/无用代码清理-2026-12-08.md and dead-code/verification.json.
