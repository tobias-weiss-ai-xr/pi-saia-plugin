#!/usr/bin/env bash
#
# =============================================================================
# LEGACY / FROZEN — NOT USED BY pi >= 0.84
#
# This script targets the retired OpenCode config layout
# (~/.config/pi/pi.json + provider.<id>.npm = @ai-sdk/openai-compatible).
# pi loads packages from ~/.pi/agent/settings.json instead and registers
# providers from extensions, so nothing here is read by a modern pi.
#
# Supported entry point: ./install.sh  (which runs `pi install <path>`)
# See KNOWN_ISSUES.md -> "Legacy src/ surface".
#
# The model tables below are FROZEN and still name models the SAIA API no
# longer serves. Set SAIA_LEGACY=1 to run it anyway.
# =============================================================================

# Refuse to run unless the caller explicitly opts into the legacy path.
if [ "${SAIA_LEGACY:-0}" != "1" ]; then
    cat >&2 <<'LEGACY_EOF'

ERROR: generate-saia-config.sh writes the retired OpenCode config format (~/.config/pi/pi.json),
       which pi >= 0.84 does not read. Installing this way has no effect.

       Use ./install.sh (or: pi install /path/to/pi-saia-plugin) instead.

       To run the frozen legacy script anyway:  SAIA_LEGACY=1 generate-saia-config.sh
LEGACY_EOF
    exit 1
fi
set -euo pipefail

# SAIA Configuration Manager for pi
# Fetches latest SAIA models from GWDG Chat AI API and generates pi configuration
# Uses curated model knowledge for accurate categorization and descriptions.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MASTER_CONFIG="$SCRIPT_DIR/pi-saia.json"

# Parse flags
INCREMENTAL=false
while [[ $# -gt 0 ]]; do
    case "$1" in
        --incremental) INCREMENTAL=true; shift ;;
        --help|-h) echo "Usage: $0 [--incremental]"; exit 0 ;;
        *) shift ;;
    esac
done

SAIA_API_KEY="${SAIA_API_KEY:-}"

# LiteLLM proxy support — if LITELLM_PROXY_URL is set, use the proxy instead of direct SAIA API
LITELLM_PROXY_URL="${LITELLM_PROXY_URL:-}"
USE_PROXY=false
if [[ -n "$LITELLM_PROXY_URL" ]]; then
    USE_PROXY=true
fi

# Profile support — select different model sets for production/dev/budget
SAIA_PROFILE="${SAIA_PROFILE:-production}"
PROFILE_CONFIG=""

if [[ "$SAIA_PROFILE" != "production" ]]; then
    MASTER_CONFIG="$SCRIPT_DIR/pi-saia-${SAIA_PROFILE}.json"
fi

configure_profile() {
    local profile="${1:-production}"
    case "$profile" in
        production)
            print_info "Using production profile (highest quality models)"
            PROFILE_CONFIG="production"
            ;;
        dev|development)
            print_info "Using development profile (balanced models, faster responses)"
            PROFILE_CONFIG="development"
            ;;
        budget)
            print_info "Using budget profile (cheapest, fastest models)"
            PROFILE_CONFIG="budget"
            ;;
        *)
            print_error "Unknown profile: $profile. Valid options: production, development, budget"
            exit 1
            ;;
    esac
}

configure_profile "$SAIA_PROFILE"

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

print_info() { echo -e "${GREEN}[INFO]${NC} $1"; }
print_error() { echo -e "${RED}[ERROR]${NC} $1"; }

if [[ -z "$SAIA_API_KEY" ]]; then
    print_error "SAIA_API_KEY environment variable not set"
    print_info "Get one at: https://chat-ai.academiccloud.de"
    print_info "Then: export SAIA_API_KEY=your_key"
    exit 1
fi

if [[ "$USE_PROXY" == "true" ]]; then
    print_info "Using LiteLLM proxy at: $LITELLM_PROXY_URL"
fi

API_BASE_URL="${LITELLM_PROXY_URL:-https://chat-ai.academiccloud.de/v1}"

TIMING_START=$(date +%s%N)

print_info "Fetching latest SAIA models..."

FETCH_START=$(date +%s)
MODELS_JSON=$(curl -s --max-time 30 "${API_BASE_URL}/models" \
    -H "Authorization: Bearer $SAIA_API_KEY")
FETCH_END=$(date +%s)
FETCH_ELAPSED=$((FETCH_END - FETCH_START))
print_info "API fetch completed in ${FETCH_ELAPSED}s"

if [[ -z "$MODELS_JSON" ]] || ! echo "$MODELS_JSON" | jq -e '.data' >/dev/null 2>&1; then
    print_error "Failed to fetch models from SAIA API"
    print_info "Why this happened: Could be an invalid API key, network timeout, or server issue"
    print_info "Check:"
    print_info "  - SAIA_API_KEY is valid (not expired or revoked)"
    print_info "  - Network connectivity to: ${API_BASE_URL}/models"
    print_info "  - Proxy/VPN settings are not blocking the request"
    if [[ -z "$FETCH_ELAPSED" || "$FETCH_ELAPSED" -ge 30 ]]; then
        print_info "  - The request timed out after 30s (server may be slow or unreachable)"
    fi
    print_info "To verify your key manually: curl -s -o /dev/null -w '%{http_code}' -H 'Authorization: Bearer <key>' ${API_BASE_URL}/models"
    exit 1
fi

MODEL_COUNT=$(echo "$MODELS_JSON" | jq -r '.data | length')
print_info "Found $MODEL_COUNT SAIA models"

# Cache last successful fetch timestamp
SAIA_CACHE_DIR="$HOME/.cache/saia"
mkdir -p "$SAIA_CACHE_DIR"
cat > "$SAIA_CACHE_DIR/last-fetch.json" <<EOF
{
  "lastFetchTimestamp": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
  "modelCount": $MODEL_COUNT,
  "profile": "$SAIA_PROFILE",
  "elapsedSeconds": $FETCH_ELAPSED
}
EOF

# --- Model categorization ---
categorize() {
    local id="$1"
    case "$id" in
        *thinking*|*r1*|deepseek-r1*)        echo "reasoning" ;;
        *coder*)                            echo "coder" ;;
        *vl-*|*vision*|internvl*)           echo "vision" ;;
        medgemma*)                          echo "medical" ;;
        teuken*|sauerkraut*)                echo "research" ;;
        devstral*)                  echo "agentic" ;;
        *120b|*235b|*675b|mistral-large*)   echo "large-context" ;;
        *)                                  echo "general" ;;
    esac
}

# --- Model metadata functions ---
# Estimated cost per 1k tokens (flat, judgment values — NOT official SAIA pricing).
# Official (exemplary, binding prices pending): https://docs.ai.gwdg.de/procurement/token-price/index.html
# ORDER MATTERS: the generic *8b* / *7b* buckets at the bottom would wrongly catch
# "...-128b", "...-397b" and "...-27b", so list specific ids/sizes above them.
get_cost_per_1k_tokens() {
    local id="$1"
    case "$id" in
        *large-4*|*1t-a52b*|*1t*)       echo "0.150" ;;  # Mistral Large 4 (1T MoE, 52B active) — flagship, above the 675B/397B tier. Handles both `mistral-large-4-1t-a52b` and `saia/mistral-large-4-1t-a52b` (must precede the `mistral*` bucket below)
        *235b*|*mistral*|*123b*|*128b*)  echo "0.075" ;;  # dense 120B+: Mistral Medium 3.5 128B, Devstral 2 123B, Mistral Large, Qwen 3 235B
        *397b*|*675b*)                  echo "0.125" ;;  # flagship: Qwen 3.5 397B-A17B, Mistral Large 3 675B
        *122b*|*120b*)                  echo "0.038" ;;  # sparse/MoE ~120B: GPT-OSS 120B, Qwen 3.5 122B-A10B
        *flash*)                        echo "0.008" ;;  # flash tier: GLM 5.3 Flash, DeepSeek V4 Flash, DeepSeek V4.1 Flash
        *coder*)                        echo "0.018" ;;  # agentic coder: Qwen 3 Coder Next (30B A3B)
        *35b-a3b*|*30b*|*glm-5.3*)     echo "0.018" ;;  # Qwen 3.6 35B-A3B, Qwen 3 / Omni 30B-A3B, GLM 5.3 (non-flash; --flash handled above)
        *27b*|*31b*|*32b*|*teuken*|*gemma-3-27b*|*eurollm*)
                                        echo "0.012" ;;  # 22B/27B/31B/32B dense tier: EuroLLM 22B, Qwen 3.8 27B, Gemma 4 31B, Teuken
        *70b*)                          echo "0.025" ;;  # 70B dense: Apertus 70B, SauerkrautLM
        *8b*)                           echo "0.003" ;;  # small: Llama 3.1 8B
        *7b*)                           echo "0.006" ;;  # small: 7B
        *)                              echo "0.015" ;;  # fallback
    esac
}

get_estimated_latency_ms() {
    local id="$1"
    case "$id" in
        *8b*|*7b|gemma-3*)        echo "fast" ;;
        *27b*|teuken*|eurollm*)   echo "moderate" ;;
        *31b*|*32b*)              echo "moderate" ;;
        *35b-a3b*|*30b*)          echo "moderate" ;;
        qwen3.5-122b*)            echo "slow" ;;
        qwen3-coder*)             echo "fast" ;;
        deepseek-r1*)             echo "slow" ;;
        *70b*)                    echo "slow" ;;
        *235b*|mistral-large*)   echo "slow" ;;
        *397b*|*675b*)            echo "very-slow" ;;
        *)                        echo "moderate" ;;
    esac
}

get_recommended_for() {
    local id="$1"
    case "$id" in
        qwen3-coder-next)          echo "agentic-coding,code-refactor,debug" ;;
        gemma-4-31b-it|qwen3-omni-30b-a3b-instruct)
                                   echo "image-analysis,multimodal,diagrams" ;;
        deepseek-v4-flash-0731|deepseek-v4.1-flash-1017|qwen3.8-27b|glm-5.3)
                                   echo "complex-reasoning,math,planning" ;;
        glm-5.3-flash|mistral-large-4-1t-a52b)
                                   echo "agentic-coding,tool-use,architecture" ;;
        qwen3.5-397b-a17b)         echo "complex-reasoning,high-quality-writing" ;;
        qwen3.6-35b-a3b)           echo "fast-reasoning,general-purpose" ;;
        meta-llama-3.1-8b-instruct) echo "quick-edits,summarization,cost-optimization" ;;
        mistral-large-4-1t-a52b)   echo "large-context,document-analysis,complex-tasks" ;;
        eurollm-22b-instruct-2512) echo "multilingual,european-languages,translation" ;;
        *)                         echo "general-purpose,chat,daily-tasks" ;;
    esac
}

include_in_profile() {
    local id="$1"
    local profile="$2"

    case "$profile" in
        production)
            include_in_profile_production "$id"
            ;;
        development|dev)
            include_in_profile_development "$id"
            ;;
        budget)
            include_in_profile_budget "$id"
            ;;
        *)
            return 0 # unknown profile, include all
            ;;
    esac
}

# Each profile helper reports inclusion through its exit status (0 = include),
# because include_in_profile() is consumed as `if include_in_profile ...`.
include_in_profile_production() {
    # Production carries the full catalog (kept in sync with src/saia.ts).
    return 0
}

include_in_profile_development() {
    local id="$1"
    case "$id" in
        qwen3.6-35b-a3b|qwen3-coder-next|glm-5.3-flash|deepseek-v4-flash-0731|qwen3-30b-a3b-instruct-2507|gemma-4-31b-it|meta-llama-3.1-8b-instruct|qwen3.8-27b|eurollm-22b-instruct-2512)
            return 0 ;;
        *)
            return 1 ;;
    esac
}

include_in_profile_budget() {
    local id="$1"
    case "$id" in
        meta-llama-3.1-8b-instruct|deepseek-v4-flash-0731|gemma-4-31b-it)
            return 0 ;;
        *)
            return 1 ;;
    esac
}

get_profile_default_model() {
    local profile="$1"
    case "$profile" in
        production)    echo "deepseek-v4-flash-0731" ;;
        development|dev) echo "qwen3.6-35b-a3b" ;;
        budget)        echo "meta-llama-3.1-8b-instruct" ;;
        *)             echo "deepseek-v4-flash-0731" ;;
    esac
}

describe() {
    local id="$1"
    local cat="$2"
    case "$id" in
        qwen3.5-397b-a17b)       echo "Qwen3.5 397B MoE (128k ctx) — Flagship reasoning, best quality" ;;
        qwen3.6-35b-a3b)         echo "Qwen3.6 35B MoE (262k ctx) — Vision, reasoning, agentic coding" ;;
        qwen3.8-27b)             echo "Qwen3.8 27B Dense (262k ctx) — Efficient reasoning" ;;
        glm-5.3-flash)           echo "GLM 5.3 Flash (1M ctx) — Agentic flagship, tool use, vision" ;;
        deepseek-v4-flash-0731)  echo "DeepSeek V4 Flash (1M ctx) — Reasoning" ;;
        qwen3-coder-next)        echo "Qwen3 Coder Next (256k ctx) — Code-specialized" ;;
        mistral-large-4-1t-a52b) echo "Mistral Large 4 (1048576 ctx) — 1T MoE flagship, vision + reasoning" ;;
        eurollm-22b-instruct-2512) echo "EuroLLM 22B (32k ctx) — Multilingual European model" ;;
        glm-5.3)                 echo "GLM 5.3 (1M ctx) — Flagship agentic reasoning" ;;
        deepseek-v4.1-flash-1017) echo "DeepSeek V4.1 Flash (~1M ctx) — Fast multimodal agentic" ;;
        qwen3-235b-a22b)         echo "Qwen3 235B MoE (128k ctx) — Large context, strong generalist" ;;
        qwen3-32b)               echo "Qwen3 32B Dense (128k ctx) — Balanced" ;;
        qwen3-coder-30b-a3b-instruct) echo "Qwen3 Coder 30B — Code-specialized" ;;
        qwen3-omni-30b-a3b-instruct) echo "Qwen3 Omni 30B — Multimodal (text+audio)" ;;
        qwen3-vl-30b-a3b-instruct)   echo "Qwen3 VL 30B — Vision-language" ;;
        qwen3-30b-a3b-thinking-2507) echo "Qwen3 30B Thinking — Chain-of-thought reasoning" ;;
        qwen3-30b-a3b-instruct-2507) echo "Qwen3 30B Instruct — General purpose" ;;
        mistral-large-3-675b-instruct-2512) echo "Mistral Large 3 675B (128k ctx) — Largest model, strong generalist" ;;
        deepseek-r1-distill-llama-70b) echo "DeepSeek R1 Distill 70B — Reasoning (Llama base)" ;;
        gemma-3-27b-it)          echo "Gemma 3 27B — Google lightweight model" ;;
        gemma-4-31b-it)          echo "Gemma 4 31B — Google latest" ;;
        llama-3.3-70b-instruct)  echo "Llama 3.3 70B — Meta strong generalist" ;;
        llama-3.1-8b-instruct)   echo "Llama 3.1 8B — Meta fast lightweight" ;;
        internvl3.5-30b-a3b)     echo "InternVL 3.5 30B — Vision-language" ;;
        teuken-7b-instruct-research) echo "Teuken 7B — German research model" ;;
        llama-3.1-sauerkrautlm-70b-instruct) echo "SauerkrautLM 70B — German-enhanced Llama" ;;
        meta-llama-3.1-8b-instruct) echo "Llama 3.1 8B — Meta lightweight" ;;
        *)                       echo "$id — $(echo "$cat" | tr '[:lower:]' '[:upper:]')" ;;
    esac
}

# Capability/limit tables mirror the live catalog (data/saia-models.json) and
# src/saia.ts. Keep them in sync when the catalog changes.
can_reason() {
    local id="$1"
    case "$id" in
        deepseek-v4-flash-0731|deepseek-v4.1-flash-1017|glm-5.3|glm-5.3-flash|mistral-large-4-1t-a52b|qwen3.5-397b-a17b|qwen3.6-35b-a3b|qwen3.8-27b)
            echo "true" ;;
        *)
            echo "false" ;;
    esac
}

get_context_window() {
    local id="$1"
    case "$id" in
        deepseek-v4-flash-0731|glm-5.3|glm-5.3-flash)
            echo "1000000" ;;
        deepseek-v4.1-flash-1017|mistral-large-4-1t-a52b)
            echo "1048576" ;;
        qwen3.6-35b-a3b|qwen3.8-27b)
            echo "262000" ;;
        meta-llama-3.1-8b-instruct)
            echo "128000" ;;
        eurollm-22b-instruct-2512)
            echo "32768" ;;
        qwen3.5-397b-a17b|gemma-4-31b-it|qwen3-30b-a3b-instruct-2507|qwen3-coder-next|qwen3-omni-30b-a3b-instruct)
            echo "256000" ;;
        *)
            echo "128000" ;;
    esac
}

supports_attachment() {
    local id="$1"
    case "$id" in
        deepseek-v4.1-flash-1017|gemma-4-31b-it|qwen3-omni-30b-a3b-instruct|qwen3.5-397b-a17b|qwen3.6-35b-a3b|qwen3.8-27b|glm-5.3-flash|mistral-large-4-1t-a52b)
            echo "true" ;;
        *)
            echo "false" ;;
    esac
}

get_output_window() {
    local id="$1"
    case "$id" in
        deepseek-v4-flash-0731|deepseek-v4.1-flash-1017|glm-5.3|glm-5.3-flash|mistral-large-4-1t-a52b|qwen3.5-397b-a17b|qwen3.8-27b)
            echo "32768" ;;
        qwen3-30b-a3b-instruct-2507|qwen3-coder-next|qwen3.6-35b-a3b)
            echo "16384" ;;
        eurollm-22b-instruct-2512|gemma-4-31b-it)
            echo "8192" ;;
        meta-llama-3.1-8b-instruct|qwen3-omni-30b-a3b-instruct)
            echo "4096" ;;
        *)
            echo "8192" ;;
    esac
}

# --- Incremental mode ---
if [[ "$INCREMENTAL" == "true" && -f "$MASTER_CONFIG" ]]; then
    FRESH_IDS=$(echo "$MODELS_JSON" | jq -r '.data[].id' | sort)
    CURRENT_IDS=$(jq -r '.provider.saia.models | keys[]' "$MASTER_CONFIG" 2>/dev/null | sort)

    if [[ "$FRESH_IDS" == "$CURRENT_IDS" ]]; then
        ELAPSED=$(echo "scale=2; ($(date +%s%N) - $TIMING_START) / 1000000000" | bc 2>/dev/null || echo "0")
        print_info "No model changes detected — skipping regeneration"
        print_info "Config generation completed in ${ELAPSED}s"
        cp "$MASTER_CONFIG" ./pi.json 2>/dev/null || true
        exit 0
    else
        print_info "Model changes detected — regenerating config"
    fi
fi

print_info "Generating pi configuration..."

# Create header
DEFAULT_MODEL=$(get_profile_default_model "$PROFILE_CONFIG")

cat > "$MASTER_CONFIG" <<HEADER
{
  "\$schema": "https://pi.code/config.json",
  "permission": {
    "bash": "allow",
    "edit": "allow",
    "read": "allow",
    "grep": "allow",
    "glob": "allow",
    "list": "allow",
    "lsp": "allow",
    "skill": "allow",
    "task": "allow",
    "todowrite": "allow",
    "todoread": "allow",
    "webfetch": "allow",
    "websearch": "allow",
    "codesearch": "allow",
    "question": "allow",
    "mymcp_*": "ask"
  },
  "formatter": {},
  "model": "saia/${DEFAULT_MODEL}",
  "provider": {
    "saia": {
      "npm": "@ai-sdk/openai-compatible",
      "name": "SAIA (GWDG Chat AI)",
      "options": {
        "baseURL": "https://chat-ai.academiccloud.de/v1",
        "apiKey": "{env:SAIA_API_KEY}"
      },
      "models": {
HEADER

# Add models
FIRST=true
echo "$MODELS_JSON" | jq -r '.data[].id' | sort | while read -r model_id; do
    [[ -z "$model_id" ]] && continue

    # Filter models based on profile
    if ! include_in_profile "$model_id" "$PROFILE_CONFIG"; then
        continue
    fi

    cat=$(categorize "$model_id")
    desc=$(describe "$model_id" "$cat")

    if [[ "$FIRST" == "true" ]]; then
        FIRST=false
    else
        echo "," >> "$MASTER_CONFIG"
    fi

    reason_flag=$(can_reason "$model_id")
    attach_flag=$(supports_attachment "$model_id")
    ctx=$(get_context_window "$model_id")
    out=$(get_output_window "$model_id")
    cost=$(get_cost_per_1k_tokens "$model_id")
    latency=$(get_estimated_latency_ms "$model_id")
    recommended=$(get_recommended_for "$model_id")

    # Build JSON fields
    fields="\"name\": \"$desc\""
    fields="$fields, \"options\": {\"enable-tools\": true, \"enable-auto-tool-choice\": true, \"tool-call-parser\": \"openai\"}"
    [[ "$reason_flag" == "true" ]] && fields="$fields, \"can_reason\": true"
    [[ "$attach_flag" == "true" ]] && fields="$fields, \"attachment\": true"
    fields="$fields, \"limit\": {\"context\": $ctx, \"output\": $out}"
    fields="$fields, \"metadata\": {\"cost_per_1k_tokens\": $cost, \"estimated_latency\": \"$latency\", \"recommended_for\": [$(echo "$recommended" | sed 's/,/","/g' | sed 's/^/\"/;s/$/\"/')]}"

    printf '        "%s": {%s}' "$model_id" "$fields" >> "$MASTER_CONFIG"
done

# Add model group aliases
ALIASES=(
    "best-for-coding:qwen3-coder-next"
    "best-for-reasoning:qwen3.5-397b-a17b"
    "best-for-vision:qwen3.8-27b"
    "best-for-agentic:glm-5.3-flash"
    "best-quality:qwen3.5-397b-a17b"
    "fastest:meta-llama-3.1-8b-instruct"
    "fastest-reasoning:qwen3.8-27b"
    "budget:deepseek-v4-flash-0731"
)

for alias_entry in "${ALIASES[@]}"; do
    alias_name="${alias_entry%%:*}"
    alias_target="${alias_entry#*:}"

    # Only include alias if the target model exists in current profile
    if echo "$MODELS_JSON" | jq -r '.data[].id' | grep -qx "$alias_target"; then
        if include_in_profile "$alias_target" "$PROFILE_CONFIG" 2>/dev/null; then
            echo "," >> "$MASTER_CONFIG"
            alias_desc="Alias for $alias_target"
            printf '        "%s": {"name": "%s", "alias": true, "options": {"enable-tools": true, "enable-auto-tool-choice": true, "tool-call-parser": "openai"}}' "$alias_name" "$alias_desc" >> "$MASTER_CONFIG"
        fi
    fi
done

# Close the saia provider section
cat >> "$MASTER_CONFIG" <<'SAIA_CLOSE'
      }
    }
SAIA_CLOSE

# Close the provider and root
cat >> "$MASTER_CONFIG" <<'ROOT_CLOSE'
  }
}
ROOT_CLOSE

# Add last_updated timestamp
LAST_UPDATED=$(date -u +%Y-%m-%dT%H:%M:%SZ)
jq --arg lu "$LAST_UPDATED" '. + {last_updated: $lu}' "$MASTER_CONFIG" > "${MASTER_CONFIG}.tmp" && mv "${MASTER_CONFIG}.tmp" "$MASTER_CONFIG"
print_info "last_updated: $LAST_UPDATED"

if [[ "$USE_PROXY" == "true" ]]; then
    # sed -i with portable backup extension (empty on GNU, required on macOS)
sed_i() { sed -i.bak "$@" && rm -f "${@: -1}.bak"; }
sed_i "s|https://chat-ai.academiccloud.de/v1|${LITELLM_PROXY_URL}|g" "$MASTER_CONFIG"
    print_info "Configured to use LiteLLM proxy: $LITELLM_PROXY_URL"
fi

# Validate JSON
if ! jq '.' "$MASTER_CONFIG" >/dev/null 2>&1; then
    print_error "Generated JSON is invalid - aborting"
    print_info "Why this happened: The model data or script output produced malformed JSON"
    rm -f "$MASTER_CONFIG"
    exit 1
fi

ELAPSED=$(echo "scale=2; ($(date +%s%N) - $TIMING_START) / 1000000000" | bc 2>/dev/null || echo "0")
print_info "Master configuration updated: $MASTER_CONFIG ($MODEL_COUNT models)"
print_info "Config generation completed in ${ELAPSED}s"

# Copy to current directory as pi.json for pi
cp "$MASTER_CONFIG" ./pi.json
print_info "Copied pi.json to current directory"
print_info "SAIA models are now available for pi — restart pi to load them."
