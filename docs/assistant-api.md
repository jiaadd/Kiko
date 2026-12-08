# Kiko travel assistant API

Private owner-scoped travel chats. `POST /functions/v1/assistant`, JSON, project `apikey` and the actual user's `Authorization: Bearer <access token>`. All responses use `Cache-Control: no-store`. No phone business cache. Reject unknown fields; max body 32 KiB. User is verified by Auth getUser and bound to JWT subject, authenticated role, session UUID and expiry; SQL rechecks the live account/session under the wallet lock. All messages are curated English; raw provider/SQL diagnostics never reach the client.

## Actions

| JSON action and fields | Response |
| --- | --- |
| `bootstrap` | `{wallet,price:5,provider:"SiliconFlow",provider_ready,consent_version:"siliconflow-v1",consent_accepted,latest_conversation,pending_request}` |
| `accept_consent`, `version:"siliconflow-v1"`, `recipient:"SiliconFlow"` | `{consent_accepted:true,consent_version:"siliconflow-v1"}` |
| `revoke_consent` | `{consent_accepted:false,consent_version:"siliconflow-v1"}` |
| `create_conversation`, `request_id:UUID` | `{conversation}` |
| `conversations`, optional `cursor`, `limit` | `{items:[conversation],next_cursor?}` |
| `history`, `conversation_id:UUID`, optional `cursor`, `limit` | `{items:[request],next_cursor?}` |
| `submit`, `conversation_id:UUID`, `request_id:UUID`, `question:String` | `{request,wallet}` |
| `status`, `request_id:UUID` | `{request,wallet}` |

- Conversation: `{id,title,created_at}`. Server ID; title starts `New chat`, then first question up to 60 characters. Creation request UUID is idempotent per owner.
- Request: `{request_id,conversation_id,question,answer,status,error_code,created_at,completed_at}`. Nullable answer/error/completion fields. Status is `pending`, `completed` or `failed`. Failed errors: `generation_failed`, `request_expired`, `invalid_session`, `consent_required`. No fence/session/provider diagnostics exposed.
- Wallet uses the existing CommunityWallet including `available`, `reserved`, `refund_debt`, check-in metadata and server/reset timestamps.
- Question is trimmed and 1–2000 Unicode characters. No caller model, amount, role, prompt, URL, context or internal proof accepted.
- Pagination limit 1–20, default 20. Cursor is `{timestamp:String,id:UUID}`, opaque to clients. Preserve original fractional seconds; do not round through a device date. Immutable `(created_at,id)` newest first; history uses request ID as cursor ID. Client reverses pairs for chronological display. Empty/short final pages omit next_cursor.
- Bootstrap prefers the owner's pending request and its conversation over any newer empty conversation. All history/status/list reads are free; other-owner IDs return generic `not_found` without existence disclosure.

## Payment and recovery

One saved valid completed reply costs exactly **5 Diamonds**, decided by the server. The SQL transaction saves the answer and commits the 5 reserved Diamonds together. `ai:<request UUID>:reserve|commit|release` ledger keys are unique per owner. New ledger kinds `ai_reserve`, `ai_commit`, `ai_release` keep existing ledger column shapes; each amount is 5. Reservation moves available to reserved; commit consumes reserved; release moves reserved back toward available. The existing `commerce_absorb_debt` trigger first absorbs releases into refund debt, so release does not promise an available increase of 5 when debt exists.

Only one pending request per owner. Reusing an existing UUID checks immutable question/conversation and returns that original state, including when the provider is now unavailable. A duplicate never generates again. A failed UUID remains failed. A new explicit send gesture may choose a new UUID; never automatically resubmit with a new UUID after timeout, logout, backgrounding or an uncertain save. Recover with status/history or the same UUID. A lost successful response cannot create a second reserve/commit or provider execution.

New requests require current consent, configured provider, live session and at least 5 available Diamonds. The durable lease lasts 90 seconds and has a random private worker fence. Completion locks wallet first, then request; it rechecks fence, pending state, deadline, original session/JWT expiry and current versioned consent. Invalid/refused/incomplete/empty/oversized/provider failures release instead of committing. A crash is recovered by the owner cleanup or one-minute SQL reaper. An uncertain save attempts a fenced failure release and returns `assistant_unavailable`; clients must query status. A late provider success after expiry/release is discarded. Cleanup does not expose wallet/history to an invalid session.

All new private tables have RLS enabled, no client policies or anon/authenticated table access. Public RPCs `assistant_action` and `assistant_finish` are service-role only; owner/session/config parameters are supplied by Edge, never client JSON. Projection helpers omit all private metadata. User/profile deletion cascades history; session deletion does not erase historical requests, but makes unfinished work fail its live completion gate.

## Consent and provider sharing

The optional AI feature requires 18+ self-attestation. First sharing requires explicit permission for `siliconflow-v1`, persisted server-side. Revocation releases unfinished work and prevents future sends until acceptance; completed history remains readable. Previous OpenAI acceptance never authorizes SiliconFlow. Withdrawal does not recall already shared information. Only question plus at most six completed pairs, bounded to 16,000 context characters, and a fixed server travel prompt are sent to SiliconFlow in China. No identity, email, social graph, media, location, auth or wallet metadata is automatically attached. Personal details typed into questions or completed history are part of the shared text. Text-only answers; no booking or live lookup.

## Errors

JSON `{code,message}` only:

| Code | HTTP |
| --- | --- |
| `invalid_request` | 400 |
| `invalid_api_key`, `invalid_session` | 401 |
| `consent_required` | 403 |
| `not_found` | 404 |
| `request_conflict`, `request_in_progress`, `insufficient_diamonds` | 409 |
| `method_not_allowed` | 405 |
| `provider_unavailable`, `assistant_unavailable` | 503 |

`insufficient_diamonds` routes to Recharge. `request_in_progress` discloses no other request data; bootstrap recovers the owner's request. `provider_ready` indicates presence of configuration, not verified model access. Failed provider generation normally returns a persisted failed request (HTTP 200); transport/save uncertainty returns 503 and requires status recovery.
