// Epic SAIA-MEMORY: the memory-layer helpers used by the pi plugin behave
// correctly for model recommendation and (opt-in) cache / change detection.
//
// User stories covered:
//   US9  As a user I want the recommended model to default sensibly to
//        deepseek-v4-flash-0731 when no preference is stored, so first-run
//        experience is predictable.
//   US10 As an operator I want the model cache and new-model detection to reuse
//        the SAIA API correctly (integration, opt-in).

import assert from "node:assert/strict"
import { rm } from "node:fs/promises"
import os from "node:os"
import path from "node:path"
import test from "node:test"
import { getRecommendedModel, fetchWithCache, checkForNewModels } from "../../src/saia-memory.ts"

const RUN_INTEGRATION = process.env.SAIA_RUN_INTEGRATION === "1" && Boolean(process.env.SAIA_API_KEY)
const SAIA_CACHE_FILE = path.join(os.homedir(), ".cache", "saia", "models.json")
const SAIA_MODELS_LIST_FILE = path.join(os.homedir(), ".cache", "saia", "pi-models-list.json")

test("US9: recommends deepseek-v4-flash-0731 when available and no preference is set", async () => {
  assert.equal(
    await getRecommendedModel(["qwen3-coder-next", "deepseek-v4-flash-0731"], {
      getPreferences: async () => ({}),
      getContext: async () => ({}),
    }),
    "deepseek-v4-flash-0731",
  )
})

test("US9: falls back to the first available model when deepseek-v4-flash-0731 is absent", async () => {
  assert.equal(
    await getRecommendedModel(["qwen3-coder-next", "glm-5.3-flash"], {
      getPreferences: async () => ({}),
      getContext: async () => ({}),
    }),
    "qwen3-coder-next",
  )
})

test("US9: returns 'unknown' when no models are available", async () => {
  assert.equal(
    await getRecommendedModel([], { getPreferences: async () => ({}), getContext: async () => ({}) }),
    "unknown",
  )
})

test("US9: favoriteModel and context.preferredModel override the default", async () => {
  assert.equal(
    await getRecommendedModel(["deepseek-v4-flash-0731", "glm-5.3"], {
      getPreferences: async () => ({ favoriteModel: "glm-5.3" }),
      getContext: async () => ({}),
    }),
    "glm-5.3",
  )
  assert.equal(
    await getRecommendedModel(["deepseek-v4-flash-0731", "qwen3-coder-next"], {
      getPreferences: async () => ({}),
      getContext: async () => ({ preferredModel: "qwen3-coder-next" }),
    }),
    "qwen3-coder-next",
  )
})

// --- Opt-in integration tests: touch the real SAIA API / local cache ----------
// Enabled with: SAIA_RUN_INTEGRATION=1 SAIA_API_KEY=... npm test
// They self-clean the cache files they create.

test("US10: fetchWithCache invokes the fetcher and returns fresh data", { skip: !RUN_INTEGRATION }, async () => {
  let calls = 0
  const result = await fetchWithCache(async () => {
    calls += 1
    return { hello: "world" }
  }, true)
  assert.equal(calls, 1)
  assert.equal(result.cached, false)
  assert.deepEqual(result.data, { hello: "world" })
})

test("US10: checkForNewModels talks to the SAIA API without throwing", { skip: !RUN_INTEGRATION }, async () => {
  const diff = await checkForNewModels()
  assert.ok(Array.isArray(diff.added))
  assert.ok(Array.isArray(diff.removed))
})

test.after(async () => {
  if (!RUN_INTEGRATION) return
  // Clean up cache artifacts written by the integration tests above.
  for (const file of [SAIA_CACHE_FILE, SAIA_MODELS_LIST_FILE]) {
    await rm(file, { force: true }).catch(() => {})
  }
})
