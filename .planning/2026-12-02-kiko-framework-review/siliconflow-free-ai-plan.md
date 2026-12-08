# SiliconFlow Free AI Implementation Plan

> Agentic workers: use superpowers:subagent-driven-development. This project reuses its existing planning directory and unborn codex/foundation-auth workspace; no commits, push, iOS build or simulator run.

**Goal:** Connect Kiko English travel chat to a currently free, accessible API without a paid fallback.

**Architecture:** Fixed server-only `https://api.siliconflow.cn/v1/chat/completions`, fixed `Qwen/Qwen3-8B`, only `SILICONFLOW_API_KEY`. Existing private history and 5-Diamond saved-reply settlement are preserved. New explicit `siliconflow-v1` permission is mandatory; old OpenAI permission is not transferable.

**Tech stack:** Existing UIKit/Swift 5/iOS 16, Supabase Postgres/Edge, dependency-free JS/fetch.

**Spec:** Latest user request requires a free provider. Groq account access failed (403 even before login); see free-ai-provider-plan.md for held proposal. Current official China pricing HTML lists Qwen/Qwen3-8B inputPrice='0', price='0', status='normal', contextLen=131072. This is current pricing, not a guarantee forever. China cloud login was reachable (307 to account login). International SiliconFlow same-name model is paid and must not be used. Official source: https://www.siliconflow.cn/pricing . Account registration/real-name verification and new key remain user steps; never reuse another vendor key.

## Global constraints

- No paid model fallback, model override, Pro prefix, international domain, tools, automatic retry or signup/upgrade on user's behalf.
- Key stays in Supabase Secrets, never source/iOS/docs/logs/memory. Fixed host; redirects fail. Request timeout 35 seconds, response limit 262144 bytes.
- Request uses `messages`, `stream:false`, `max_tokens:1200`, `enable_thinking:false`; no unsupported OpenAI/Groq reasoning/store/background fields.
- Context is at most last 6 completed pairs, dropping complete oldest pairs until <=16000 Unicode chars; current question 1..2000. Only prompt/question/context goes to provider.
- Only one finished assistant text choice with finish_reason='stop' is accepted. Reject tool calls/refusal/truncation/empty/nontext/embedding/malformed/over12000chars. Never save reasoning.
- Keep auth/session verification, wallet-first locking, fenced completion, idempotency, status recovery and 5-Diamond cost. Any provider error (including 429) releases existing reservation; no retry/regenerate.
- Consent recipient SiliconFlow, version siliconflow-v1. Reaccept required; old history stays readable. Migration invalidates old consent and releases old pending work without deleting history/ledger.
- Privacy: China provider, inference text transient/discarded after calculation, not used for pretraining/fine-tuning per July30 privacy1.4; metadata/logs retained, automated content checks, legal/security exceptions. Do not invent a fixed retention or zero-retention guarantee. Source https://docs.siliconflow.cn/docs/legals/privacy-policy . Developer/end-user processing is explicitly described there; integration stays server-side, no API-key resale/distribution.
- No new iOS build/run under this configuration task. Use focused Deno/mock contract tests, isolated PGlite migration regression, static native/resource checks. Real reply requires key; do not label it tested before then.

## Review focus

1. Old consent/stale native bootstrap must not silently share to new recipient.
2. Missing key, quota errors and invalid output must not debit or regenerate.
3. Fixed China free model/host/key; paid international service or arbitrary redirects impossible.
4. Legal/permission copy must disclose actual recipient, context and processing location.
5. Preserve old readable history, wallet/ACL/RLS and exact native signing/navigation.

## Tasks

- [x] Provider agent owns provider.js + assistant_test.js. Observe RED for new endpoint/model/key and strict Chat Completion decoding, then GREEN. Add 429-through-handler release check, malformed/refusal/tools/length/timeout/size/context/request/no-fallback assertions. Only mock fetch, no secrets or real network. Deno runtime /tmp/hihey-deno-2.9.6 available.
- [x] Root owns core.js current version/error and new migration 20261204024234_siliconflow_free_assistant.sql. Inspect current cloud schema/function (already done; original migration matches cloud, service_role-only RPC). Widen historical constraints; replace action body for provider/version; invalidate old consent wallet-first and expire old leases; update only AI FAQ body. Test real assistant SQL + migration in isolated PGlite with synthetic minimal profile/session/wallet projection fixtures; no cloud users. Preserve actual auth/settlement logic.
- [x] Native/legal agent owns AI models/service/controller, account deletion copy and bundled terms/privacy. Require provider='SiliconFlow' + consentVersion='siliconflow-v1' before grant/send/retry. Keep old chats free/readable. English prompt names recipient and China processing, six recent pairs, cost and revocation. Static checks only; update existing meaningful AI tests if needed without changing project membership.
- [x] Root updates current docs/setup/README and plan evidence. Preserve dated historical tests/deployment records. Fresh read-only review of complete change and fix material findings. Run focused backend + static checks; no broad unrelated testing.
- [x] Root deploys reviewed migration/Edge to company Kiko only if coherent without key, preserves existing custom Auth/verify_jwt setting. Readback schema/ACL/source/hash; missing key remains not-ready without reserve. Credential has been saved; exact hosted QA flow and cleanup are recorded in free-ai-evidence/. Native remains unbuilt in this task.

## Ledger

2026-12-04: Current source still original OpenAI adapter; Groq draft implementation was restored before source agents edited. Backend schema readback confirmed original action and checks, service_role-only execute; pending requests0. User reports VPN also cannot open Groq; local homepage/login/keys each403. Root and independent source researcher confirmed SiliconFlow China zero-priceQwen3-8B, reachable login and official privacy/enduser-app integration references. Operator key question pending. Root owns deployment and avoids real account probes with unrelated secrets.

2026-12-04 implementation update: Provider Deno RED9passed/13failed -> GREEN22passed; isolated SQL REDoldprovider -> GREEN16passed; added stale-client recipient requirement REDmissingrejection -> GREEN18passed. Native7files + AIService request + existingAIConversationTests source updated; no iOS build/XCTest execution. Fresh review initiallyclean, rootidentifieddynamicoldclientconsent risk; acceptance now requires recipient:SiliconFlow in core/SQL/native (followup review pending).

Secret configuration: user authorized saving supplied SiliconFlow key. Browser extension API timed out repeatedly; native Chrome AX path worked on verified Thingtill Org/Kiko Secrets. SILICONFLOW_API_KEY saved, cleared form and saved row/digest observed; local SHA256 comparison matched. No plaintext secret in source/evidence files. Initial directproviderprobe200 returned finishedEnglish but geographical mistakes; stricterpromptstilldoesnotguaranteerouteaccuracy. Comparison freeQwen3.5-4Balsomistakes, nochangefromQwen3-8B. Preserve accuracy notice; don'tclaimfactualtravelacceptance.

Deployment must follow recipientfix review: SQLfirst thenEdge withverify_jwtfalse + existingcustomauth. Full hosted flow will use a disposable clearly QA account, no existing user content or wallet. Account deletion requested after acceptance; no real purchase required.


2026-12-04 final update: Fresh independent recipient review found no remaining material issue. Final Deno24/24 and PGlite18/18 exit0; Swift grammar6files and Ruby68app/14test membership exit0. First Swift invocation used an incorrect Account/ path and failed before reading the file; rg resolved actual AccountDeletion/ and corrected parse passed. No iOS build/run/XCTest was performed.

Migration applied first via company MCP, actual version20261204024234; local migration renamed byte-identically and test reference aligned. assistant v3 ACTIVE, verify_jwtfalse preserves custom Auth verification. All3deployedJS read back exactly; current version/recipient requirement, historical constraint widening and service-only RPC ACL verified. Post-DDL checks completed with the same2pre-existing warnings, documented with remediation links.

Hosted positive acceptance completed with one clearly QA-owned disposable account: unknown-email login -> register ->10checkin -> accepted exact newrecipient -> savedEnglishpackinganswer ->5available/0reserved. SameUUID retry/status/history confirmed same answer, exactly1reserve+1commit/5each. Missing/wrongrecipient denied400; revoke allowed oldhistory and rejectednewsend403 without charge. OwnDELETE accepted; realworker purged Auth/profile/wallet/AI rows (all0), jobpurged/finishedfalse under3hmargin. No actualusercontent/wallet touched; no purchase performed. Evidence free-ai-evidence/{deployment,hosted-flow,verification}.json and README.md. Provided key scan4739textfiles found0matches; no secret in repository.

Status: complete for free-provider configuration and hosted-chain acceptance. Latest native/legal edits are source/static only; previous132native pass snapshot does not cover them. Model-generated itinerary facts remain unreliable; no current-info guarantee. No commit/push/merge.

## Next Step
Deliver this configuration and verification result. Rebuild/native regression only under the corresponding user testing request; Apple/APNs/formal public legal URLs/mail setup remain separate external gates.
