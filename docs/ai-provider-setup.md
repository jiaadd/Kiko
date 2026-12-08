# Assistant operator setup

## Current provider — 2026-12-04

User requires a free API. Kiko targets **SiliconFlow China**, fixed `Qwen/Qwen3-8B`. The [official China price page](https://www.siliconflow.cn/pricing) currently lists input and output as zero; this is current pricing, not a perpetual guarantee. The international same-name model is paid and is not used. No Pro prefix, model override, paid fallback or automatic upstream retry exists.

Company project: **Thingtill Org / Kiko / dmbxaalmrqnypjprlwbx**, Singapore. `SILICONFLOW_API_KEY` was saved through encrypted Edge Function Secrets; its displayed digest matched the provided key. The key is absent from iOS, source, tests and evidence files. Old OpenAI/Groq credentials are ignored. Recheck pricing before releases, avoid automatic recharge and stop the assistant if free availability changes. TopenRouter had no public zero-price chat model; Groq console returned403 before login in the user's environment. Neither is an active target.

## Contract

- Fixed `https://api.siliconflow.cn/v1/chat/completions`; redirects fail; key stays server-side.
- Request: model/messages/stream:false/max_tokens:1200/enable_thinking:false. No tools, streaming, provider chat IDs, background jobs or live lookup.35-second timeout including response consumption;262144-byte response cap.
- Question1–2000 Unicode characters. At most6 completed pairs; drop oldest whole pairs until context is at most16000 Unicode characters. No profile/email/social graph/media/device location/auth/wallet metadata is added. Details typed into a question are part of that question.
- One chat.completion assistant text choice, index0, finish_reason:stop;1–12000 Unicode characters. Reject truncation, errors, tools/refusals/audio, embeddings, bad JSON/UTF-8 and oversized bodies. Ignore reasoning metadata; never render/save it.
- HTTP429, other failures and invalid output use existing fenced failure/release. No generation retry or model fallback. A saved valid reply still costs5 Diamonds; current free upstream pricing does not change Kiko's product price.

References: [Chat API](https://docs.siliconflow.cn/docs/api/chat-completions-post), [limits](https://docs.siliconflow.cn/docs/userguide/faqs/rate-limit-and-upgradation), [account verification](https://docs.siliconflow.cn/docs/userguide/faqs/authentication).

## Permission and privacy

New siliconflow-v1 permission is required; previous openai-v1 acceptance is not transferred. Acceptance also requires recipient:SiliconFlow, preventing stale native notice payloads from authorizing a different recipient. Migration preserves old history, invalidates old consent and releases pending old requests. Native grant/new send/unknown retry require provider SiliconFlow and version siliconflow-v1. History/status/revoke remain available. Optional AI requires18+ self-attestation without collecting birth date; overall community eligibility is unchanged.

Bundled terms/privacy1.1 and UI name SiliconFlow and China processing. Its July30 policy describes transient inference and no pretraining/fine-tuning from inputs/outputs, with operational metadata, automated checks and legal/security exceptions. Do not promise fixed retention or guaranteed zero retention. [Privacy](https://docs.siliconflow.cn/docs/legals/privacy-policy), [terms](https://docs.siliconflow.cn/docs/legals/terms-of-service).

## Deployment and recovery

Apply the new consent migration **before** Edge deployment; the reverse could use old consent for a new recipient. Deploy index/core/provider together. Preserve existing verify_jwt:false because core itself checks project key, actual Auth getUser, subject/session/expiry and service-only RPCs. Never weaken auth for probes.

Existing wallet-first locking, worker fence,90-second lease, idempotent status recovery, refund-debt trigger and account deletion remain. Cron kiko-assistant-expiry remains unchanged: every minute, fixed owner SQL private.assistant_reap(). Missing provider configuration cannot reserve new Diamonds or disable free history/status.

Deployed SQL migration `20261204024234_siliconflow_free_assistant` before assistant Edge version3 ACTIVE; all three deployed JS files read back byte-identically. Provider/version/recipient requirement and service-role-only RPC ACL were read back. [Current deployment and hosted acceptance](/Users/shangbao666/Desktop/Project/Kiko/.planning/2026-12-02-kiko-framework-review/free-ai-evidence/README.md); implementation plan is siliconflow-free-ai-plan.md. Original assistant-deployment.json and assistant-boundary-probes.json are dated historical OpenAI-module evidence, not new source identity.

## Verification boundaries

Focused Deno tests24 passed; isolated PGlite18 passed with real assistant functions/migration and minimal synthetic session/wallet projection fixtures. They do not test live Auth, cron, concurrency or refund-debt triggers. Native/project/resource checks passed; the3 new XCTest cases are source only, with no iOS rebuild in this configuration task.

Synthetic real provider calls returned HTTP200 and finished English text via the exact decoder. Example itineraries contained geographical mistakes even after prompt refinement, so these checks do **not** establish factual travel accuracy. The app retains its AI accuracy notice and official-source advice; no booking/visa/live-information guarantee is made. Another free small-model comparison also had errors; it did not justify switching models. Hosted acceptance also passed: a disposable QA account registered, received10 daily-checkin Diamonds, obtained one completed English packing reply and finished at5 available/0 reserved. Same-request retry, status and history returned the original result with one reserve/commit pair; revocation preserved history and blocked a new send without charge. QA Auth/profile/wallet/AI rows were then observed absent; deletion job is purged, not finished during its three-hour protection window. These HTTP checks do not execute the native App.
