# Kiko AI travel assistant implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development. Execute sequentially with independent task review and one final review. User already authorizes automatic continuation; no repeat approval gate.

**Goal:** Replace the Ai shell with private, recoverable travel chats billed5 Diamonds only for a complete saved valid reply.

**Architecture:** UIKit client → authenticated assistant Edge → service-only Postgres RPCs and fixed OpenAI Responses API. Durable request fences/expiry and atomic wallet+history settlement enforce one debit per request. Existing wallet/debt/account lifecycle reused.

**Tech Stack:** UIKit / Swift5 / iOS16; Foundation ephemeral REST; Supabase Postgres/RLS/pg_cron/Edge JavaScript; fixed official OpenAI HTTPS endpoint (no extra SDK dependency).

**Spec:** ai-assistant-design.md in this directory, approved docs/项目框架与功能盘点.md and docs/钻石充值与消费规则.md. Original /Users/shangbao666/Desktop/图库-37/海外社交38/ai 规划师.png.

## Global Constraints
- Only /Users/shangbao666/Desktop/Project/Kiko. UIKit / Swift5 / iOS16 / com.kiko.app / English. Preserve current account/recovery, social/community and StoreKit wallet. Do not reread the secret-bearing Downloads source TXT. No commits/push/worktree/scratch deletion in this unborn checkout.
- No build/typecheck/test-body execution/run/simulator/provider calls/purchases. Permitted: Swift frontend parse explicit Swift5, Ruby project/resource structure, JSON/plist/XML parsing, JS syntax and SQL AST; regression source is unexecuted, not passing-test/RED-GREEN evidence.
- Cloud only reviewed DDL/Edge deployment/readback and unauthorized/malformed probes in company link_6b0403d58eec81918317c6345bfbca37 / Kiko dmbxaalmrqnypjprlwbx. No fake users, emails, chats, wallet credits/debits or model calls. No secrets in source/output or app.
- Exact5 Diamonds per saved valid completed reply; server decides price, owner, context and states. Missing provider configuration, invalid/incomplete/refusal/empty output or unpersisted result cannot debit. Idempotent request UUIDs and immutable payload; same request retries return existing result. No phone business cache; only ephemeral view/session state.
- Existing private.wallets / diamond_ledger / commerce debt trigger are authority. New ledger kinds ai_reserve/ai_commit/ai_release without column changes. Wallet-first locks, atomic save/commit or release, worker fence and90s expiry with one-minute reaper. Do not modify prior applied migrations.
- Original prototype composition with Kiko travel wording and existing unchanged AIPrototype decorative art; responsive native controls, keyboard safe area/dynamic text, five existing tabs. No fake replies, sample-user portraits or whole-screen screenshots.
- Generation-guard all late tasks/results, scrub on logout/change, preserve RecoveryLifecycle. Reads/history free. Pending or uncertain request resumes by status, never a new automatic paid submission. First provider share requires explicit server-versioned consent.

## Frozen public interface
POST /functions/v1/assistant, apikey + actual user Bearer, JSON no-store; errors {code,message} curated English, strict per-action allowlist. Fields use snake_case.
- {action:"bootstrap"} → {wallet:CommunityWallet,price:5,provider:"OpenAI",provider_ready:Bool,consent_version:"openai-v1",consent_accepted:Bool,latest_conversation:AIConversation?,pending_request:AIRequest?}. Own pending request takes precedence when resuming, even if another device created a newer empty conversation.
- {action:"accept_consent",version:"openai-v1"} → {consent_accepted:true,consent_version:"openai-v1"}.
- {action:"revoke_consent"} → {consent_accepted:false,consent_version:"openai-v1"}. Future sends require permission again; fenced completion rechecks consent and discards/releases an unfinished request when consent was revoked. History remains readable. Do not claim previously shared data is recalled.
- {action:"create_conversation",request_id:UUID} → {conversation:AIConversation}. Creation idempotent per user/request UUID; server UUID conversation, initial title "New chat" then first question title (max60 chars).
- {action:"conversations",cursor?:{timestamp:String,id:UUID},limit?:1...20} → {items:[AIConversation],next_cursor?:AICursor}. Sort immutable created_at/id desc; preserve cursor precision.
- {action:"history",conversation_id:UUID,cursor?:AICursor,limit?:1...20} → {items:[AIRequest],next_cursor?:AICursor}. Newest-first request pairs, client displays chronologically; opaque created_at/request_id cursor. Own conversation only, no other-owner existence/data leaks.
- {action:"submit",conversation_id:UUID,request_id:UUID,question:String} → {request:AIRequest,wallet:CommunityWallet}. Trimmed1...2000 chars. Existing same UUID validates question+conversation then returns state even if provider presently unavailable. New request only after consent/config/available5/no other pending. Provider execution bounded35s. Never caller amount/model/URL/role/context/internal proof.
- {action:"status",request_id:UUID} → {request:AIRequest,wallet:CommunityWallet}. No generation, no charges. Unknown404 generic.
- AIConversation {id:UUID,title:String,created_at:String}. AIRequest {request_id:UUID,conversation_id:UUID,question:String,answer:String?,status:"pending"|"completed"|"failed",error_code:String?,created_at:String,completed_at:String?}. No worker fence, provider raw body, auth/session IDs or other-user metadata returned. Price shown from bootstrap, client never sets it.
- insufficient_diamonds409 routes Recharge; request_conflict409 preserves original; request_in_progress409 identifies no other request data; consent_required403; provider_unavailable503; not_found404; invalid_session401.

## Review Focus
1. Lost submit response after committed answer: same request/status/history recovers once, never double-model/debit (Task1 SQL/Edge regression + Task2 fake service).
2. Cleanup races late provider success, refund debt and logout: exactly one terminal commit/release, no stranded reserved balance or cross-account rendering (Task1 fence/expiry/invalid-session regression; Task2 late task).
3. Duplicate request UUID with changed question/conversation, stolen other-owner IDs or injected internal model/amount fields: reject without disclosure/debit (Task1 regressions/negative probes).
4. Provider HTTP failure/refusal/incomplete/malformed/empty/oversized response, missing key: fail without charge, preserve history and avoid raw diagnostics (Task1 adapter regression source; Task2 unavailable/error UX).
5. Empty/short cursor pages, multiple history reloads and keyboard/dynamic type/tab/account transitions: explicit load/retry controls and no duplicates/old state (Task2 cursor/identity regression source and static source review).

## Task 1: Durable assistant backend
**Files:** new CLI-named supabase/migrations/*_ai_assistant.sql; supabase/functions/assistant/{index.js,core.js,provider.js}; supabase/tests/assistant_test.js and assistant_regression.sql; docs/assistant-api.md and ai-provider-setup.md. No native/shared plan/deployment changes.
**Consumes:** private.social_live/available, private.community_wallet, private.wallets/diamond_ledger, commerce_absorb_debt. **Produces:** frozen public interface plus service-only assistant_action/assistant_finish and private expiry helper, private3-table schema, one named cron job.
- [x] Write regression source for Focus1–4 before backend source: assertions on one reserve/commit/release; mismatched UUID; reaper/success fencing; absent provider with valid backend; strict Auth and field gates; actual provider decode statuses. Do not execute bodies.
- [x] Inspect current Supabase source and docs, discover installed CLI help then generate new migration. Preserve all prior migration hashes. Add RLS/revoke default ACLs/private tables and covering FK indexes. Cron helper service-only/invocation cron only; fixed named job no secrets/network input. Reaper runs wallet-first, bounded batches, terminal/fence recheck, opportunistic own cleanup.
- [x] Implement strict handler real getUser/JWT subject/session/expiry binding and SQL live gates, body allowlist/limits, service-only settlement. At most one pending per user, durable90s lease. On provider/save error attempt fenced failure release; crash recovered by cron. Store original session only privately for live completion gate. Do not allow invalid-session cleanup to expose returned history/wallet.
- [x] Fixed official https://api.openai.com/v1/responses, OPENAI_API_KEY and optional OPENAI_MODEL default gpt-6.1-terra. store:false, reasoning none for selected default, no tools/background/provider conversation IDs, max_output_tokens1200. Send bounded last6 completed pairs (total max16000 chars) plus current question and server prompt, no identity. HTTP timeout35s. Validate complete output text1...12000, reject refusal/incomplete/malformed; no content logs. Conservative fail closed on save uncertainty.
- [x] Document exact API/Secrets/error/reaper/ledger semantics. Static JS syntax+SQL/PLpgSQL AST, exact5price/fences/ACL source evidence only; no test execution/cloud/provider. Full task report with commands/results/limits, no commit.

## Task 2: Prototype AI conversation UI
**Files:** replace Kiko/Features/Community/TravelAssistantViewController.swift; new Kiko/Features/AI/{AIModels.swift,AIService.swift,AIConversationState.swift,AIHistoryViewController.swift,AIChatUI.swift}; minimal CommunityTabBarController dependency/router wiring, WalletService ledger explanations; KikoTests/AIConversationTests.swift; regenerate project/scheme. No backend/shared plan/deployment changes.
**Consumes:** frozen API through existing AccountStore.authorized/ephemeral APITransport, CommunityScreenLifecycle and shared wallet route. **Produces:** init(service:AIService), onNeedsDiamonds callback; full existing Ai tab plus hidden-tabbar History child, generation-guarded shutdown.
- [x] Regression source Focus1/2/5 plus missing-provider/history/consent states before UI source; explicit fake transition signals (no fixed yields/sleeps). Do not execute.
- [x] Implement typed API/models opaque cursors, account-scoped service, in-memory conversation state with retained stable request UUID until authoritative terminal state. No files/UserDefaults business persistence; safe curated error-code mapping in AI module.
- [x] Preserve original shell composition using existing unchanged AIPrototype crop (view original first), add native black/gray conversation bubbles, examples fill input free, composer, balance/cost, first-share consent; history/new chat controls and actual routes. Render response text, no pretend reply/provider readiness.
- [x] Load bootstrap/latest history on foreground/reentry, giving own pending_request priority; manually load older pages with dedupe/cycle guard. Short/empty pages retain footer. Submit once; response loss polls status same UUID bounded, timeout then explicit Check status. Retry failed terminal request requires fresh user gesture/UUID and clear5-Diamond copy, never hidden generation. Client cancellation only stops display, reentry discovers pending. Data sharing control can revoke provider consent server-side and accurately explains future sharing stops; history stays readable.
- [x] Account/screen generations guard every await; stop polling on background/disappearance and scrub on end. Preserve draft while in-memory same screen where safe; clear on identity end. New chat cannot discard an uncertain pending request; first resolve via status/history.
- [x] Add correct AI ledger explanations and Recharge callback. Existing Wallet observer and recovery ownership unchanged. Ruby project regeneration/checker, Swift5 parse all source, assets/plist/XML only; no build/typecheck/tests/runtime. Report evidence.
- [x] Add required-reason privacy manifest for actual WalletUI.systemUptime timer usage (NSPrivacyAccessedAPICategorySystemBootTime /35F9.1, trackingfalse); generator/checker resource membership and plist parse. Do not claim absence of collected account/chat data. This is a concrete carried resource gap, no timer behavior change.

## Task 3: Integration, review, deployment and record
**Files:** root README/config status, docs/第五模块-AI旅行助手.md, scripts/probe_assistant.mjs, supabase/config.toml, deployment/manifest docs, task plans.
- [x] Compare actual frozen contract and source identities. Review Task1 and Task2 after each; scoped fix loops only. One whole-module final review with deferred/rulings visible, at most one final fix wave + scoped rereview.
- [x] Reviewed DDL/assistant deploy companyKiko only. Read back migration/schema/RLS/RPC ACL/fences/cron source+schedule/function source/version; verify prior deployed functions unchanged. Negative unauthorized/malformed probes only and zero business counters.
- [x] Final static checks/manifests and truthful docs: source/backend vs pending OPENAI_API_KEY/model access/native positive acceptance. No claims of real model reply, successful paid chat or compiled UI. Preserve scratch and all historical modules.

## Self-review / execution order
Task1→Task2 Frozen API, Task1→Task3 SQL/Edge/cron and Task2→Task3 navigation/assets/ledger labels agree. Constraints carry5exact, no persistence and no runtime/test bodies across tasks. No additional structured itinerary/booking/support scope. Only sequential implementers, task-scoped reviewer, final single review. Execute after wallet final source gate/deployment is complete; preparation here does not replace that gate.
