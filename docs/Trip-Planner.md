# Kiko Trip Planner

English UIKit feature for the existing Kiko project. One new paid action: **20 Diamonds per complete valid plan saved**. Existing chat replies remain 5 Diamonds and photo/video publication remains 10.

## User flow

AI → Trip Planner → city, 1–7 days, total USD budget per person excluding travel to the city, style and optional preferences → adult/sharing permission and explicit 20-Diamond confirmation → generation/status recovery → Open saved trip. Me → My Trips and AI → Trip Planner → My Trips both load the owner's saved plans from Supabase.

Plans include a budget summary, morning/afternoon/evening activities, transport suggestions, and a packing checklist. Viewing, manual text editing, checklist updates and deletion are free. Each edit uses a revision check; a conflicting edit requires the latest server version. Deleting a trip does not refund its generation charge. AI suggestions are not bookings or verified current travel information.

## API

`POST /functions/v1/trip-planner`, public API key plus authenticated user access token. The function checks Auth user, token expiry and live session, then calls service-only RPCs. Owner, price, model, result and wallet fields are never accepted from the client.

| Action | Fields | Result |
|---|---|---|
| bootstrap | — | wallet, price20, provider/consent details, pending_request |
| generate | request_id UUID, draft | request + wallet |
| status | request_id | request + wallet |
| trips | optional cursor, limit1–20 | items + next_cursor |
| trip | trip_id | trip |
| update_trip | trip_id, operation_id UUID, revision, document | latest trip + applied_revision |
| delete_trip | trip_id | ok |

Draft: destination2–80 Unicode code points, days1–7, integer budget_usd1–100000, style relaxed/culture/food/adventure, preferences0–500. Document: title1–100, budget_summary1–1000, exactly day_count days numbered from1, morning/afternoon/evening/transport each3–600, packing1–20 unique item-1…item-20 with text1–160 and packed boolean. Document UTF8 bound24576 bytes. Timestamps in cursors stay opaque to preserve database precision.

## Settlement and recovery

Wallet-first database transactions reserve20 once, then save a validated complete plan and commit20 together. Invalid/truncated output, generation failure, expiry, original-session invalidation, or revoked consent releases the reservation through the existing refund-debt-aware wallet trigger. A private consent trigger fences pending trips transactionally, including revoke→reaccept races. The expiry cron handles abandoned pending requests.

Same owner/request UUID with the same normalized draft returns its original status without another model invocation or charge; different details conflict. A completed request whose trip was deleted cannot recreate it. An uncertain local request stays frozen across page/background transitions inside the current owner's in-memory state, including when another device has a different pending request. Explicit original retry reuses its UUID and draft. No business content is stored in a local database/cache.

Edits freeze operation UUID, original revision and document before sending. Exact retry returns the current latest trip and never reapplies an old edit. Different payloads or stale revisions conflict. Private trip/request/edit rows cascade with the existing profile/account deletion process.

## AI and disclosures

Fixed free SiliconFlow model `Qwen/Qwen3-8B`, fixed HTTPS endpoint; secret only in Supabase Secrets. The plan request sends the five draft fields, with no chat/profile/social/media/location context. Same adult permission and recipient as the existing assistant; the new generation confirmation identifies the fields and cost explicitly. Existing AI sharing, bundled/public English legal v1.2, support and wallet ledger labels describe the new action.

## Verification

Evidence: `.planning/2026-12-02-kiko-framework-review/trip-planner/`. Local fixtures verify actual SQL state transitions and the original wallet debt trigger; hosted checks use isolated temporary owners. Final delivery records the actual deployed sources, native test count, installed artifact and UI observations. Local fixture success alone is not hosted or runtime proof.

Final 2026-12-04: native full suite **187 executed, 0 failures**. Trip/hosted legal Node tests21/0, actual SQL17groups/0, existing assistant/commerce41/0. Company migration and trip-planner v1 / privacy v5 are deployed with exact source readback. Real2-day and7-day generation, native1-day generation,20-Diamond settlement, exact retry, owner isolation, free edit/checklist/reload, stale revision, deletion and consent revoke→reaccept fencing were exercised. Both owned QA accounts are physically purged, including their trips, requests, edits, AI data, sessions and wallets. The original11profiles/13publishedposts/44comments and Alex475Diamonds remain unchanged.

## AI conversation toolbar

History, New chat and Data sharing now stay above the transcript, outside its scroll view. Long replies, older-reader position, Latest and the keyboard composer retain their existing behavior. The24-turn viewport regression checks visible tappable44-point actions at the bottom, while reading older content and after resize. Actual UI checked a4431-character hosted answer, history/reopen, new chat and a visible software keyboard. Native trip editing also returns exactly once to its detail. Maximum accessibility font was not separately exercised in live UI.
