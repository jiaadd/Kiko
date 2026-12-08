# Email Continue — 2026-12-08

## Approved design

Keep Kiko's climbing interface. Match HiHey's ordinary email flow: one Continue action signs in an existing account or automatically registers a server-confirmed new email using the entered password. No second confirmation screen, guest mode, Apple sign-in, or reference-project routing. Wrong passwords remain errors. Preserve recovery, legal links, secure-session storage and cancellation fences.

## Implementation and verification

1. Preserve the current source baseline; add focused AccountStore cases for existing/new email, invalid credentials, short new password, mismatched challenge, late responses and failed registration.
2. Add an email continuation operation whose login and registration share one generation. Wire Continue to it and remove the obsolete confirmation controller/route. Preserve layout, theme and other account entries.
3. Update the account FAQ and the factual registration sentence in bundled/public terms. Keep unrelated support configuration and public-handler behavior unchanged.
4. Parse changed Swift, inspect references and project membership, run public legal tests, and verify the retained review account via normal authenticated profile/wallet reads. No iOS build or simulator run in this edit scope; new XCTest cases remain unexecuted.
5. Deliver the retained account credentials to the user. Keep only non-sensitive identity/gift evidence and invalidate temporary verification sessions; preserve the account for the user's review.

## Status

Complete for implementation, static and hosted verification. Four Swift files parse, 13 public legal Node tests and six anonymous HTTP checks pass. Eight new native tests remain unexecuted. Normal password/profile/wallet/history reads verify the retained account and one promotional500 grant. Independent read-only review found no actionable issues. The 210 native tests recorded on December 7 describe the previous revision and do not certify this new client login flow. HiHey remained read-only.
