# Free AI Provider Implementation Plan

**Current status (2026-12-04): proposed Groq plan on hold, not implemented or deployed.** User's direct access to Keys returns JSON Forbidden, including with VPN. Current local fetch independently reproduced HTTP 403 application/json on homepage, login and keys. The root cause (policy, region, IP reputation or another permission rule) is not disclosed; do not claim it is definitely geography or browser state. Provider/native agents stopped before editing. Root restored temporary core consent edits and removed an incomplete local migration harness. No cloud writes, account registration, secret changes or AI generation were performed in this free-provider search. Existing OpenAI source/consent remains consistent and unconfigured. Current action: verify a genuinely free accessible alternative, including SiliconFlow China exact free models and service terms.

> For agentic workers: use superpowers:subagent-driven-development for the independent provider and native copy tasks. Existing project planning directory overrides the skill default. No commit, push, iOS build, or simulator run.

**Goal:** Replace the unconfigured OpenAI adapter with Groq Free Plan for English travel chat, preserving private history, consent and 5-Diamond settlement.

**Architecture:** Fixed server-only Groq Chat Completions endpoint and production `openai/gpt-oss-120b`; only `GROQ_API_KEY` is read. No fallback, automatic retry, paid tier, external tools or alternate upstream. Groq consent is a new `groq-v1` version; previous OpenAI consent never authorizes sending to Groq.

**Tech Stack:** Existing UIKit/Swift 5/iOS 16, Supabase Postgres/Edge Functions, dependency-free fetch/JS tests.

**Spec:** User's 2026-12-04 instruction insists on a free provider on another platform. Groq official Free Plan limits currently list GPT-OSS 120B at 30 RPM / 1,000 RPD / 8,000 TPM / 200,000 TPD (organization shared, account-specific exceptions). Free depends on the account remaining Free Plan. Key is not yet supplied. Source: https://console.groq.com/docs/rate-limits and https://console.groq.com/docs/billing-faqs . TopenRouter public pricing had no zero-price chat model; supplied embedding model cannot return chat text. No existing third-party secret may be forwarded to Groq.

## Global constraints

- Preserve the existing navigation, social/wallet features, UIKit, deployment target and signing.
- API keys never enter iOS, files, logs or memory; operator adds `GROQ_API_KEY` to company Kiko Secrets.
- Provider output is accepted only as a single completed assistant text response, bounded to 12,000 Unicode characters. Reject truncation, tool calls, refusals, bad JSON, errors and oversized bodies.
- Request 35-second timeout, redirect errors, bounded context, no user identifiers/profile/social/media/location in upstream payload, and no chain of thought persisted.
- 429 or any failed generation releases the reservation through the existing fenced settlement. A successful saved response still costs 5 Diamonds; no product pricing change is requested.
- Keep old chats readable. New provider consent is explicitly required; migration invalidates/release pending work created under old consent, preserves history and ledger.
- Describe Groq's retention accurately: default no inference-content retention, up to 30 days for reliability/abuse exceptions (legal exceptions), US retention; do not claim ZDR is enabled.

## Review focus

1. Existing OpenAI consent or stale clients must not authorize Groq or charge silently.
2. Quota errors, incomplete output and timeout must not produce a debit or regenerate.
3. Only Groq's fixed endpoint receives its key; redirects and paid fallbacks are blocked.
4. Consent/legal text must match the actual recipient, context and retention, including readable old history.
5. Deployment/source/tests are distinguished from live reply acceptance, which requires a new Groq key and Free account verification.

## Tasks

- [ ] Provider: update `supabase/functions/assistant/provider.js` and `supabase/tests/assistant_test.js`. First run focused failing contract tests for Groq endpoint/model/secret/readiness/finished text/429/no retry/no redirect. Use `include_reasoning:false` and `reasoning_effort:'low'` (GPT-OSS does not support reasoning_format). Set stream/store false, max_completion_tokens 1200, request only messages; retain last six complete pairs and bounded context. Preserve service interface `{ready, generate}` and decodeOutput export. Run JS suite under Node compatibility harness if Deno unavailable.
- [ ] Authorization/database: new dated migration broadens historical consent constraints; requires `groq-v1` in current action and returns provider Groq; invalidate old accepted consent and expire pending old requests transactionally; update Help FAQ. Core validator only accepts groq-v1. Inspect cloud schema/function source before migration. Preserve security/ACL/session/idempotency/lock ordering. Verify old version rejected and new accepted, and read back cloud source/ACL/constraints.
- [ ] Native/legal: replace active OpenAI-recipient copy with Groq in AI, deletion, bundled terms/privacy. Respect dynamic server consentVersion. Add a client gate if a stale/mismatched provider could result in an inaccurate permission prompt. Static source/resource checks only; do not build.
- [ ] Docs/review: update current setup README/status with free-only choice, key/Free Plan setup, exact provider contract, quotas and live acceptance still pending. Preserve dated historical evidence. Fresh-context review of all changed files; fix material findings; run focused regression/static checks.
- [ ] Deployment/acceptance: deploy reviewed Edge + migration to company Kiko only, preserving existing custom auth. Read back deployed source identity. No live generation until new key is configured. If still missing, final explicitly states that live AI reply is pending key, with exact remaining step.

## Ledger

2026-12-04: Plan created from current source (unborn codex/foundation-auth, all project files untracked). Existing workspace is authoritative; creating a worktree would lose the actual project. No commit required. Research subagent independently confirmed Groq commercial end-user integration and privacy; OpenRouter free has lower quota and variable upstream. Selected GPT-OSS 120B for answer quality with same published free quota as 20B. No API credential for Groq exists yet; operator question is pending. Only synthetic text may be used for a later probe.

2026-12-04 access update: Groq key setup question answered with Forbidden before login; no key created. New question answered direct page access (not key creation). Current network no-auth GETs homepage/login/keys each 403; remote web reader could read pages, which does not establish user access. Isolated PGlite baseline test demonstrated old source still returns OpenAI/openai-v1/accepted=true; it was an expected RED for a proposed provider migration, not an app regression. No Groq migration was written. Tests need a new recipient/version if a different provider is chosen. Reusable Deno runtime exists at /tmp/hihey-deno-2.9.6; do not import other project credentials/configuration.
