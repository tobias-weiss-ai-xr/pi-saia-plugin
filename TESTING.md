# Testing — pi-saia-plugin

This document describes the **epics** and **user stories** that must be tested for the
SAIA provider plugin for the [pi coding agent](https://pi.dev), and maps each story to a
concrete test in the `test/` suite.

## How to run

```bash
# Behavioral / unit suite (Node's built-in test runner via tsx)
npm test

# Legacy structural smoke tests (file layout, JSON, shell syntax)
npm run test:smoke

# Optional: live SAIA API + local cache integration tests
SAIA_RUN_INTEGRATION=1 SAIA_API_KEY="$SAIA_API_KEY" npm test
```

The unit suite lives in `test/unit/`:

| File | Epic | Stories |
|------|------|---------|
| `test/unit/catalog.test.mjs` | SAIA-CATALOG | US1, US2, US3, US4 |
| `test/unit/legacy.test.mjs` | SAIA-LEGACY | US5, US6, US7, US8 |
| `test/unit/memory.test.mjs` | SAIA-MEMORY | US9, US10 |
| `test/unit/facts-collector.test.mjs` | SAIA-FACTS | US11, US12, US13, US14, US15 |
| `test/unit/facts-invariants.test.mjs` | SAIA-FACTS | US16, US17, US18 |
| `test/unit/hygiene.test.mjs` | SAIA-HYGIENE | US19, US20, US21 |
| `test/unit/docs.test.mjs` | SAIA-DOCS | US22, US23, US24 |
| `test/unit/contract.test.mjs` | SAIA-CONTRACT | US25, US26 |
| `test/unit/provider.test.mjs` | SAIA-PROVIDER | US27, US28, US29, US30 |
| `test/integration/wire.test.mjs` | SAIA-PROVIDER | US27, US28, US29, US30 (on the wire) |

---

## Epic SAIA-CATALOG — Provider catalog correctness

> As a pi user I want the SAIA provider to expose a complete, internally
> consistent catalog of models (base models + aliases) registered with the
> OpenAI-compatible SAIA API, so that model selection works for every
> documented model.

### US1 — Every documented model is registered
- **Given** the `SAIA_MODELS` catalog in `extensions/index.ts`
- **When** pi loads the plugin
- **Then** all 18 base models are present, ids are unique, and each has the
  required fields (`id`, `name`, `reasoning`, `input` incl. `text`,
  `contextWindow`, `maxTokens`, `cost`).
- **Test:** `catalog.test.mjs` → "registers every documented base model",
  "every base model has the required provider fields".

### US2 — Aliases resolve to real models and inherit capabilities
- **Given** the alias entries (`best-for-coding`, `budget`, …)
- **When** a user selects an alias
- **Then** it maps to an existing base model and inherits that model's
  `reasoning`, `input`, and `contextWindow`.
- **Test:** `catalog.test.mjs` → "every alias resolves to a real model and
  inherits its capabilities".

### US3 — Reasoning / vision flags and token limits match the docs
- **Given** the documented reasoning and multimodal model sets
- **When** the catalog is validated
- **Then** the `reasoning` flag set and the `image`-input set exactly match the
  documentation, and notable token limits (e.g. `glm-5.3-flash` and
  `deepseek-v4-flash-0731` at 1M, `deepseek-v4.1-flash-1017` at 1048576,
  `eurollm-22b-instruct-2512` at 32768) are correct.
- **Test:** `catalog.test.mjs` → "reasoning flags match the documented
  reasoning models", "vision (image) models are exactly the documented
  multimodal set", "token limits for notable models match the docs".

### US4 — Provider registers under id `saia` with the OpenAI-compatible API
- **Given** pi invokes the plugin's default export
- **When** `registerProvider` is called
- **Then** id is `saia`, `baseUrl` is `https://chat-ai.academiccloud.de/v1`,
  `api` is `openai-completions`, `apiKey` is `$SAIA_API_KEY`, and the models
  object is the exact catalog.
- **Test:** `catalog.test.mjs` → "registers the provider under id 'saia'…".

---

## Epic SAIA-LEGACY — Legacy entry-point logic

> As a maintainer I want the legacy plugin entry point (`src/saia.ts`) to keep
> its categorization, capability, and profile logic deterministic and in sync
> with the primary catalog, so generated configs never lie about a model.

### US5 — Deterministic model categorization
- **Given** a model id
- **When** `categorizeModel(id)` is evaluated
- **Then** it returns one of the valid categories
  (reasoning/agentic/coder/large-context/medical/vision/general) and the
  known models land in the documented buckets.
- **Test:** `legacy.test.mjs` → "categorizeModel returns a valid category…".

### US6 — Capability flags are consistent with categorization
- **Given** reasoning / attachment helpers
- **When** evaluated for representative models
- **Then** `canReason`/`supportsAttachment` agree with `categorizeModel`, and
  `getModelMetadata` encodes `category`, `limit`, and flags correctly.
- **Test:** `legacy.test.mjs` → "capability flags are consistent…",
  "getModelMetadata encodes category, limits and flags".

### US7 — Profile selection filters models predictably
- **Given** `SAIA_PROFILE` (production / development / dev / budget)
- **When** `getProfileDefaultModel` and `includeInProfile` are evaluated
- **Then** production includes everything, budget is a strict subset
  (incl. `meta-llama-3.1-8b-instruct`, `deepseek-v4-flash-0731`), and the
  default model per profile is correct.
- **Test:** `legacy.test.mjs` → "profile default model and inclusion filter…".

### US8 — Aliases resolve to real model ids
- **Given** the `ALIASES` map in `src/saia.ts`
- **When** each alias is inspected
- **Then** its target is a real base model id.
- **Test:** `legacy.test.mjs` → "every alias resolves to a real model id".

---

## Epic SAIA-MEMORY — Memory-layer helpers

> As a user I want the recommendation and cache helpers to behave predictably,
> so first-run and repeated usage are stable.

### US9 — Recommended model defaults sensibly
- **Given** no stored preference
- **When** `getRecommendedModel(available)` is called
- **Then** it returns `deepseek-v4-flash-0731` when available, otherwise the
  first available model, otherwise `unknown`.
- **Test:** `memory.test.mjs` → "recommends deepseek-v4-flash-0731 when
  available…", "falls back to the first available model…", "returns 'unknown'
  when no models are available".

### US10 — Cache and change-detection talk to the SAIA API (integration)
- **Given** `SAIA_RUN_INTEGRATION=1` and a valid `SAIA_API_KEY`
- **When** `fetchWithCache` / `checkForNewModels` run
- **Then** the fetcher is invoked and model diffs are computed without error.
- **Test:** `memory.test.mjs` → "fetchWithCache invokes the fetcher…",
  "checkForNewModels talks to the SAIA API…" (skipped unless integration
  enabled; self-cleans cache artifacts).

---

## Regression notes

- `extensions/index.ts`: `SAIA_MODELS` was not exported, which blocked unit
  testing of the catalog. It is now exported for tests.
- `src/saia.ts`: helper functions/categories were private; they are now
  exported (`categorizeModel`, `canReason`, `supportsAttachment`,
  `getContextWindow`, `getOutputWindow`, `getModelMetadata`,
  `getModelDescription`, `ALIASES`, `getProfileDefaultModel`,
  `includeInProfile`) so they can be asserted directly.

---

## Epic SAIA-FACTS — Auto-collected model facts are correct and complete

> As a repo consumer I want `scripts/collect-saia-model-info.mjs` to turn the
> live API, the GWDG docs table and the curated reasoning map into a clean,
> unopinionated catalog — with every ambiguity reported as a gap instead of
> guessed — so `data/saia-models.json` is trustworthy enough to curl and build
> on.

### US11 — Docs context displays parse to exact token counts
- **Given** docs cells like "65k", "256K", "1M", "1.05M"
- **When** `parseContextWindow` runs
- **Then** they become 65000/256000/1000000/1050000 (decimal k/M), and garbage
  stays `null` — never a guess.
- **Test:** `facts-collector.test.mjs` → "context window display values parse
  to exact token counts".

### US12 — Recommended sampling parses to vendor params
- **Given** "temp=0.8, top_p=0.9" style docs cells
- **Then** `parseRecommended` yields `{temperature, top_p}` and returns
  `undefined` for dashes/prose.
- **Test:** `facts-collector.test.mjs` → "recommended sampling parses temp/top_p
  and tolerates garbage".

### US13 — Docs names match API ids (Instruct drift; external excluded)
- **Given** "Gemma 4 31B Instruct" vs `gemma-4-31b-it`, and closed/external docs
  rows
- **Then** `matchDocsRow` strips the trailing "Instruct" and matches, and
  external models are never matched.
- **Test:** `facts-collector.test.mjs` → "docs names match API ids including
  Instruct-suffix drift".

### US14 — Reasoning entries resolve by longest prefix
- **Given** overlapping prefixes (`qwen3-` false, `qwen3.5-` true)
- **Then** `reasoningFor` picks the longest match; unknown ids report
  `{supported: null}` for gap tracking.
- **Test:** `facts-collector.test.mjs` → "reasoning entries resolve by longest
  prefix, unknown → null".

### US15 — The merge reports every gap honestly
- **Given** a live model with no docs row, a docs row with no API model, and a
  closed + an embeddings row
- **Then** `buildCatalog` fills `api_without_docs`, `docs_without_api` (external
  and embeddings excluded) and `reasoning_unknown`, and leaves missing facts
  null rather than guessing.
- **Test:** `facts-collector.test.mjs` → "buildCatalog merges all three sources
  and reports every gap honestly".

### US16 — The committed facts file satisfies its contract
- **Given** `data/saia-models.json`
- **Then** ids are unique, every model accepts text, has a parsed context
  window and a decided reasoning flag, and `gaps` is empty.
- **Test:** `facts-invariants.test.mjs` → "data/saia-models.json satisfies the
  catalog contract".

### US17 — The curated reasoning map covers every live model
- **Given** `scripts/reasoning-models.json`
- **Then** prefixes are unique, every live model resolves via longest prefix
  exactly as recorded in the data file, and every supported entry cites vendor
  sources.
- **Test:** `facts-invariants.test.mjs` → "the curated reasoning map covers
  every live model exactly".

### US18 — Supported models name their vendor API surface
- **Given** any model with `reasoning.supported === true`
- **Then** it carries a `toggle` or `effort` param so clients know what to send.
- **Test:** `facts-invariants.test.mjs` → "supported models name their vendor
  API surface".

---

## Epic SAIA-HYGIENE — retired models and hand-curated tables stay dead

> As a user I want no shipped surface (runtime code, skills, docs) to
> recommend a model that 500s because SAIA retired it, and no metadata to
> sneak back in as literals.

### US19 — No shipped surface mentions a retired model
- **Given** the retired set (glm-4.7, qwen3.8-2.4t-a95b, qwen3.5-122b-a10b,
  qwen3.6-27b, medgemma-27b-it)
- **Then** none of extensions/index.ts, src/saia.ts, src/saia-memory.ts,
  generate-saia-config.sh, setup-wizard.sh, skills/saia-models.md, FAQ.md,
  README.md contain one. (CHANGELOG is history and exempt.)
- **Test:** `hygiene.test.mjs` → "no shipped surface mentions a retired model".

### US20 — Sync script carries taste, not facts-as-literals
- **Then** the sync script contains no hardcoded context windows, no
  FORCE_INCLUDE/MODEL_METADATA tables, and reads facts via `fact_for`.
- **Test:** `hygiene.test.mjs` → "sync script carries taste, not
  facts-as-literals".

### US21 — Shell entry points parse
- **Then** `bash -n` passes on sync + generate + setup scripts.
- **Test:** `hygiene.test.mjs` → "shell entry points parse".

---

## Epic SAIA-DOCS — the documentation can never lag the catalog

> As a user I want README/skill/FAQ claims to be enforced by CI, so docs
> never recommend dead models or stale limits again.

### US22 — README model table matches the live catalog exactly
- **Test:** `docs.test.mjs` → "README model table matches the live catalog
  exactly" (id set + context windows vs. data/saia-models.json).

### US23 — Documented default model is the shipped default
- **Test:** `docs.test.mjs` → "documented default model is the shipped
  default" (`saia/deepseek-v4-flash-0731`).

### US24 — The raw-catalog curl URL is correct
- **Test:** `docs.test.mjs` → "the raw-catalog curl URL is correct"
  (https; codeberg 302s plain http silently).

---

## Epic SAIA-CONTRACT — the data file's own structure is consistent

> As a repo consumer I want the data file internally verifiable, so the
> catalog cannot claim models the API never returned.

### US25 — models[] derives from the recorded live snapshot
- **Test:** `contract.test.mjs` → "models[] is derived from the recorded live
  snapshot" (same ids, same input/output modalities).

### US26 — Provenance fields are present and well-formed
- **Test:** `contract.test.mjs` → "provenance fields are present and
  well-formed" (parseable generated_at, https source URLs).

---

## Epic SAIA-PROVIDER — what the plugin sends on the wire is correct

> As a pi user I want the model id, message roles, thinking effort and endpoint
> that leave my machine to be ones SAIA actually accepts, so an alias is not an
> opaque 404 and `--thinking` is not a 400.

These invariants live in two layers: `test/unit/provider.test.mjs` checks the
*generated provider* with no network, no key and no `pi` binary (so CI always
runs it), and `test/integration/wire.test.mjs` runs the real `pi` binary against
`test/mock-saia-server.mjs` — also without a key — to assert what actually goes
over the wire.

### US27 — Aliases resolve instead of 404ing
- **Given** an alias id such as `best-for-coding`
- **When** pi sends the request
- **Then** the payload carries the real model id (`qwen3-coder-next`), the alias
  id never reaches SAIA, and the alias entry advertises exactly the capabilities
  of its target (context window, output limit, modalities, reasoning flag).
- **Guard:** a `before_provider_request` hook emitted by the generator. Without
  it every alias returns `404 Model Not Found`, because pi forwards an
  unrecognised model id verbatim.
- **Test:** `provider.test.mjs` → "the provider rewrites alias ids on the wire";
  `wire.test.mjs` → "every alias is rewritten to its target model id" (all 8).

### US28 — Thinking levels land on values the vendor accepts
- **Given** `--thinking minimal` on `openai-gpt-oss-120b`
- **Then** pi must not send `minimal`: that backend answers `400 ...
  reasoning_effort='minimal' is not supported by Harmony. Supported values are:
  high, medium, low.`
- **And** `--thinking max` on `glm-5.3-flash` must actually send `max` — pi's
  default mapping clamps `xhigh`/`max` down to `high`, which makes maximum effort
  unreachable.
- **Guard:** `thinkingLevelMap`, generated from the curated `effort.values` in
  `scripts/reasoning-models.json` (name match first, then nearest value, ties
  towards more effort).
- **Test:** `provider.test.mjs` → "a thinking-level map only uses values the
  vendor API accepts"; `wire.test.mjs` → "--thinking sends a reasoning_effort the
  vendor accepts" (all six levels on `openai-gpt-oss-120b`).

### US29 — The endpoint is overridable, blank falls back
- **Given** `SAIA_BASE_URL` set to a gateway, a proxy or `http://127.0.0.1:<port>`
- **Then** the provider uses it; given a blank/whitespace value it falls back to
  the canonical URL instead of producing `https://` garbage.
- **Why it matters beyond users:** the override is what makes the hermetic wire
  suite possible at all — without it there is no way to test the two bugs above
  without a key and a shared HPC service.
- **Test:** `provider.test.mjs` → "$SAIA_BASE_URL overrides the endpoint"; every
  `wire.test.mjs` case runs through the override.

### US30 — The system prompt is never sent as `developer`
- **Given** any model
- **Then** the request carries a `system` message and never a `developer` one —
  SAIA answers `400 {"message":"Unexpected message role."}` for the OpenAI
  `developer` role, which pi sends unless the model declares
  `compat.supportsDeveloperRole = false`.
- **Test:** `wire.test.mjs` → "the system prompt is sent as `system`, never
  `developer`".
