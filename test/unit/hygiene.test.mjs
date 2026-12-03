// Epic SAIA-HYGIENE — retired models and hand-curated metadata tables stay
// dead.
//
// User stories covered:
//   US-H1  As a user I want no shipped surface (runtime code, skills, docs)
//          to recommend a model that 500s because SAIA retired it.
//   US-H2  As a maintainer I want the sync scripts to contain no literal
//          context windows or force-include tables — facts come from the
//          collector, taste stays in the taste tables.
//   US-H3  As a maintainer I want every shell entry point to at least parse.

import assert from "node:assert/strict"
import test from "node:test"
import { execFileSync } from "node:child_process"
import { existsSync, readFileSync } from "node:fs"
import { fileURLToPath } from "node:url"

// Git Bash's bash only parses POSIX-style paths; a `fileURLToPath` result like
// C:\Users\... breaks `bash -n` the same way it broke the collector script.
function posixPathForBash(url) {
  const filePath = fileURLToPath(url)
  return process.platform === "win32"
    ? execFileSync("cygpath", ["-u", filePath], { encoding: "utf8" }).trim()
    : filePath
}

const RETIRED_IDS = ["glm-4.7", "qwen3.8-2.4t-a95b", "qwen3.5-122b-a10b", "qwen3.6-27b", "medgemma-27b-it"]

// Everything a user or pi session can read: runtime code, shipped skills,
// user-facing docs. (CHANGELOG is history and exempt.)
const SHIPPED_SURFACES = [
  "extensions/index.ts",
  "src/saia.ts",
  "src/saia-memory.ts",
  "src/generate-saia-config.sh",
  "src/setup-wizard.sh",
  "skills/saia-models.md",
  "FAQ.md",
  "README.md",
]

test("US-H1: no shipped surface mentions a retired model", () => {
  for (const path of SHIPPED_SURFACES) {
    const content = readFileSync(new URL(`../../${path}`, import.meta.url), "utf8")
    for (const id of RETIRED_IDS) {
      assert.ok(!content.includes(id), `${path} still references retired model ${id}`)
    }
  }
})

test("US-H2: sync script carries taste, not facts-as-literals", () => {
  const sync = readFileSync(new URL("../../scripts/sync-saia-models.sh", import.meta.url), "utf8")
  assert.ok(!sync.includes("131072"), "sync script hardcodes a context window")
  assert.ok(!sync.includes("FORCE_INCLUDE"), "force-include table resurrected")
  assert.ok(!sync.includes("MODEL_METADATA"), "hand-curated metadata table resurrected")
  assert.ok(sync.includes("fact_for"), "sync script must read facts from the data file")
})

test("US-H3: shell entry points parse", () => {
  for (const script of ["scripts/sync-saia-models.sh", "scripts/check-model-drift.sh", "src/generate-saia-config.sh", "src/setup-wizard.sh"]) {
    execFileSync("bash", ["-n", posixPathForBash(new URL(`../../${script}`, import.meta.url))], { stdio: "pipe" })
  }
})

// US-H4: the hand-curated metadata functions in generate-saia-config.sh must
// route model ids by their size markers. Regression: unanchored *8b*/*7b* globs
// also matched "...-128b" ids, putting 120B+ models in the 8B cost/latency
// buckets (0.003 vs 0.075, fast vs moderate).
test("US-H4: metadata buckets anchor size globs and rank 128B ids correctly", () => {
  const script = posixPathForBash(new URL("../../src/generate-saia-config.sh", import.meta.url))
  // Source only the metadata functions — the script's main body must not run.
  const functions = ["get_cost_per_1k_tokens", "get_estimated_latency_ms", "get_recommended_for"]
    .map((fn) => execFileSync("sed", ["-n", `/^${fn}()/,/^}/p`, script], { encoding: "utf8" }))
    .join("\n")
  assert.ok(functions.includes("get_recommended_for()"), "failed to extract metadata functions")

  const bucket = (fn, id) =>
    execFileSync("bash", ["-c", `${functions}\n${fn} "${id}"`], { encoding: "utf8" }).trim()

  assert.equal(bucket("get_cost_per_1k_tokens", "meta-llama-3.1-8b-instruct"), "0.003", "8B ids keep the small bucket")
  assert.equal(bucket("get_cost_per_1k_tokens", "acme-128b-instruct"), "0.075", "128B ids land in the 128B bucket, not the 8B one")
  assert.equal(bucket("get_estimated_latency_ms", "acme-128b-instruct"), "moderate", "128B ids must not get 8B latency")
  assert.equal(bucket("get_estimated_latency_ms", "meta-llama-3.1-8b-instruct"), "fast", "8B ids keep fast latency")
  assert.notEqual(bucket("get_recommended_for", "acme-128b-instruct"), "quick-edits,summarization,cost-optimization", "128B ids must not get the 8B use-case recommendation")
  assert.equal(bucket("get_cost_per_1k_tokens", "qwen3.5-397b-a17b"), "0.125", "flagship 397B bucket")
})

test("US-H5: package.json files-manifest lists only paths that exist", () => {
  // `pi install` / npm pack ship exactly this list — a stale entry breaks
  // installs the same way opencode's dangling bin entries did.
  const pkg = JSON.parse(readFileSync(fileURLToPath(new URL("../../package.json", import.meta.url)), "utf8"))
  assert.ok(Array.isArray(pkg.files) && pkg.files.length >= 5, "files manifest suspiciously small")
  const repoRoot = new URL("../../", import.meta.url)
  for (const entry of pkg.files) {
    const stat = existsSync(new URL(entry, repoRoot))
    assert.ok(stat, `files entry "${entry}" does not exist in the repo`)
  }
  // and the pi plugin surface that package.json declares must be real
  for (const surface of pkg.pi?.extensions ?? []) {
    assert.ok(existsSync(new URL(surface, repoRoot)), `pi.extensions "${surface}" does not exist`)
  }
  for (const surface of pkg.pi?.skills ?? []) {
    assert.ok(existsSync(new URL(surface, repoRoot)), `pi.skills "${surface}" does not exist`)
  }
})
