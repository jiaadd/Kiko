# Public support worker — 2026-12-04

## Scope and status

- Project: `/Users/shangbao666/Desktop/Project/Kiko`.
- Assigned independent support subtask of `submission-three-items-spec.md` and `submission-three-items-plan.md`.
- Implementation and local verification complete. Root owns cloud deployment, `private.support_settings.support_url`, integrated runners, and native link verification.
- Only changed `supabase/functions/privacy/core.js`, new `supabase/functions/privacy/support.js`, `supabase/tests/privacy_test.mjs`, and this worker note. No Git commit/push, cloud call, native build, browser, simulator, or dependency installation.

## Implementation

- Anonymous GET/HEAD resource: `https://dmbxaalmrqnypjprlwbx.supabase.co/functions/v1/privacy/support`.
- Separate static English support body, independent of generated legal documents. Includes Kiko, `yhxy@kiko.com`, safe support contact details, recovery, post/profile/message/comment reporting and blocking, Blacklist, My Reports, account deletion, wallet/consumable-purchase help, current SiliconFlow AI help, and canonical Terms/Privacy URLs.
- Recovery wording is conditional on receipt. No asserted delivery, response deadline, company entity/address, or information-collecting form.
- Same existing text/plain UTF-8, no-store, nosniff, restrictive CSP, and no-referrer headers. Handler reads only method and URL pathname; body is static and independent of authorization, cookies, query values, credentials, database, or user content.
- Existing write guard remains 405 with `Allow: GET, HEAD`; unknown GET/HEAD routes stay 404. HEAD returns no body. Both canonical and local function-prefixed paths and one trailing slash are supported.
- New tests invoke the actual handler. Existing 8 tests retained, 4 added; guard tests expanded for the support resource. No new source-grep or standalone prose tests.

## UI/source alignment

- Verified existing native labels: Me > Settings > Help & Support, Contact Support, My Reports, Blacklist, Deletion of account, Forgot password?, Send reset link, Recharge, Refresh / retry, Report post, Block traveler, profile Report/Block, message Report message, conversation Report user/Block.
- New comment copy uses the agreed Report comment / Block user contract; root must finish/deploy those native actions as part of the integrated task.
- My Reports does not display the report UUID, so the support text asks for the visible submitted time/reason when questioning a decision.
- Current canonical legal documents and AI models name SiliconFlow and 5 Diamonds per saved successful reply. The old seed migration still mentions OpenAI; no historical migration was changed by this worker.

## RED/GREEN evidence

Command: `node --test supabase/tests/privacy_test.mjs`.

Baseline before test additions: exit 0, 8 tests / 8 pass / 0 fail.

RED after tests and before any handler/support implementation: exit 1.

```text
✖ anonymous support GET serves help without reflecting request credentials or query data
  AssertionError: 404 !== 200
✖ support HEAD has the same public headers as GET and an empty body
  AssertionError: 404 !== 200
✖ support accepts only its canonical or local function path and a single trailing slash
  AssertionError: assert.ok(canonical.startsWith('Kiko Support\n'))
✔ existing legal responses keep their baseline UTF8 bytes and complete headers
ℹ tests 12
ℹ suites 0
ℹ pass 9
ℹ fail 3
ℹ cancelled 0
ℹ skipped 0
ℹ todo 0
ℹ duration_ms 248.221761
```

Final GREEN after implementation and copy/source review: exit 0. Exact output:

```text
✔ anonymous support GET serves help without reflecting request credentials or query data (25.215378ms)
✔ support HEAD has the same public headers as GET and an empty body (0.430313ms)
✔ support accepts only its canonical or local function path and a single trailing slash (1.230551ms)
✔ existing legal responses keep their baseline UTF8 bytes and complete headers (2.581063ms)
✔ anonymous privacy returns the current English body with all 11 sections (0.678792ms)
✔ terms returns its own body and public crosslink (0.636553ms)
✔ GET and HEAD disable caching and MIME guessing (0.83272ms)
✔ write methods cannot modify public documents (3.337567ms)
✔ unknown document paths fail closed with 404 (2.143142ms)
✔ query strings and a single trailing slash preserve the selected document (1.009873ms)
✔ public protocol body remains within native UTF8 response limit (0.171447ms)
✔ configuration uses this project and the public function is explicitly anonymous (1.114783ms)
ℹ tests 12
ℹ suites 0
ℹ pass 12
ℹ fail 0
ℹ cancelled 0
ℹ skipped 0
ℹ todo 0
ℹ duration_ms 183.819164
```

Static parse: `node --check supabase/functions/privacy/core.js` and `node --check supabase/functions/privacy/support.js`, both exit 0 with empty output.

### Broader runner attempt and limits

`node --test supabase/tests/*_test.*` exited 1: Node reported 19 entries / 12 pass / 7 fail / 0 skipped. All 12 privacy cases passed; seven other files failed before running assertions because the directory mixes runtimes/import maps and external test dependencies:

- `account_deletion_test.js`, `assistant_test.js`, `push_test.js`, `support_test.js`: `ReferenceError: Deno is not defined`.
- `commerce_test.js`: `ERR_MODULE_NOT_FOUND: Cannot find package 'apple'` (Deno import-map alias).
- `free_ai_migration_test.mjs`, `social_feedback_test.mjs`: `ERR_MODULE_NOT_FOUND: Cannot find package '@electric-sql/pglite'`.

These are runner/dependency load failures; this worker does not claim the mixed backend suite passed. Root notified to use established integrated runners; no out-of-scope runtime or dependency changes.

### Read/discovery corrections

The assigned `plan.md` path does not exist; the actual plan is `submission-three-items-plan.md`. Initial `index.ts` and guessed UI paths did not exist; corrected to `privacy/index.js` and real source paths discovered with `rg`. A wallet glob had no matches; reran against the known `WalletViewController.swift` and `WalletUI.swift`. One accidental first read targeted a nonexistent skill path, with no filesystem mutation. No test or implementation failure was hidden by these discovery corrections.

## Byte preservation and deployment manifest

Captured old handler response bytes before implementation, then asserted literal SHA-256 and byte lengths in the real handler tests. Final responses:

| Resource | UTF-8 bytes | SHA-256 |
|---|---:|---|
| `/privacy` | 13031 | `eae9f12fbd21e1ebcaa61faef373a45be7fee540b76553f362afe784651095b2` |
| `/privacy/terms` | 11015 | `ae6d65fe0695a2e42ecbd101be4e939529b3f9be86b3c74c0f814bcb0da5ec26` |
| `/privacy/support` | 4936 | `3f7cf66522d2f962263c5ec8c187e7ba640f6eef0ec2730555c5d2cd3a653403` |

Exact local GET headers for all three resources; old legal HEAD headers are identical with an empty body:

```json
{"cache-control":"no-store","content-security-policy":"default-src 'none'; frame-ancestors 'none'","content-type":"text/plain; charset=utf-8","referrer-policy":"no-referrer","x-content-type-options":"nosniff"}
```

Final independent source hash check: `Preserved canonical legal sources/generator: 4/4 SHA-256 matches.`

| Preserved file | SHA-256 |
|---|---|
| `supabase/functions/privacy/documents.js` | `9a69094871049a7ef9eddcfde392aaebbe04033cfcdf858fed9169f2ad9e2d5b` |
| `Kiko/Resources/Legal/privacy.html` | `fbf17a80a1024568cae9604e481c4866119e2fe082362ca173889b0b1cd3e04e` |
| `Kiko/Resources/Legal/terms.html` | `ae9a3de693e2d6f8b829b87ebe241da70ba2af1ed3a41b7f2f20e3ce52c5b0af` |
| `scripts/generate_public_legal.py` | `a5c8ed97b0c22527820939575162dc97333beab525be7a8e89ad51658c902de6` |

Deploy the existing privacy function with its complete source set: unchanged `index.js`, modified `core.js`, unchanged `documents.js`, and **new `support.js`**. An explicit API/MCP file list must include the new imported module. Keep existing anonymous configuration; no new platform or dependency.

| Deploy/test file | SHA-256 |
|---|---|
| `supabase/functions/privacy/index.js` | `b035c45cdcb7cba311470c5d5af6b624089fb3a2de3197bcbfd7ddaa2c5e1b85` |
| `supabase/functions/privacy/core.js` | `070496768d4be91bec67aecab517a6d59633a1bf3f2b40db7d7fa6337fda10d3` |
| `supabase/functions/privacy/support.js` | `b0c70a8ce8cf7a2b92086a91bb21cc9c01fbbcac563d3ce3b4e20e2e1c0bdca6` |
| `supabase/tests/privacy_test.mjs` | `0c196cf0aba95b8733cde8793a2056af8a04c4154e02eab773b65d9bbba43147` |

## Official documentation checked

- Scanned the [Supabase changelog index](https://supabase.com/changelog.md) for relevant breaking changes.
- [Edge Function routing](https://supabase.com/docs/guides/functions/routing.md): retain the function-name URL prefix and existing lightweight handler.
- [Edge Function limits](https://supabase.com/docs/guides/functions/limits.md) and the [HTML/XHTML shared-domain restriction](https://supabase.com/changelog/29633-xhtml-responses-are-only-allowed-with-a-custom-domain-enabled): the existing shared-domain endpoint intentionally serves plain text. This is a JS module import, not a newly deployed static asset.

## Root handoff

1. Deploy complete privacy source including `support.js`; verify anonymous public GET/HEAD and guards against the deployed route.
2. Set `private.support_settings.support_url` to the canonical `/privacy/support` URL through root's migration/config workflow.
3. Compare deployed old legal response bytes with the above baseline; verify native Help & Support receives and opens Support website.
4. Use established backend/native runners for integrated acceptance. No claim of live deployment or email receipt is made by this worker.
