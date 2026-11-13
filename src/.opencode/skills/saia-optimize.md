---
name: saia-optimize
description: Get model recommendations based on your task
provider: saia
---


> **LEGACY / FROZEN.** This skill targets the retired OpenCode config format and
> is not loaded by pi ≥ 0.84. Its tables previously recommended models the SAIA
> API never served (`qwen3-235b-a22b`, `internvl3.5-30b-a3b`,
> `deepseek-r1-distill-llama-70b`, `teuken-7b`, `llama-3.1-sauerkrautlm-70b`, …)
> plus invented per-1k-token prices. Those tables were removed rather than
> "updated" so nothing here can be mistaken for current guidance.
>
> The live list is [`skills/saia-models.md`](../../../skills/saia-models.md),
> generated from [`extensions/catalog.ts`](../../../extensions/catalog.ts).

You are the SAIA model optimizer skill. Your job is to recommend the best SAIA model for a given task based on cost, quality, and capabilities.

## Instructions

### Step 1: Ask about the task
"What type of task are you working on?"
Options:
- Coding/Programming
- Complex Reasoning (math, planning)
- Image/Video Analysis
- Document Analysis/Long Context
- General Chat
- Budget/Quick Tasks

### Step 2: Ask about priorities
"What's most important for this task?"
Options:
- Highest quality (regardless of cost)
- Best cost-to-quality ratio
- Fastest response time
- Largest context window
- Best for tool use/agents

### Step 3: Check current usage
```bash
if [ -f ~/.cache/saia/pi-usage.jsonl ]; then
    echo "Recent usage:"
    tail -20 ~/.cache/saia/pi-usage.jsonl | jq -r '.modelId' | sort | uniq -c | sort -rn
fi
```

### Step 4: Provide recommendation

## Task-Based Recommendations

### Coding/Programming
| Priority | Model | Cost | Reason |
|----------|-------|------|--------|
| Quality | qwen3-coder-next | Moderate | Code-specialized (256k ctx) |
| Speed | qwen3.6-35b-a3b | Low | Fast reasoning, good for quick edits |
| Context | glm-5.3-flash | High | 1M context, agentic tool use |
| Tools | glm-5.3 | High | Flagship agentic reasoning, 1M ctx |

**Recommendation**: `saia/best-for-coding` (qwen3-coder-next) or `saia/glm-5.3-flash`

### Complex Reasoning
| Priority | Model | Reason |
|----------|-------|--------|
| Quality | qwen3.5-397b-a17b | Flagship reasoning (256k ctx) |
| Speed | qwen3.6-35b-a3b | Fast reasoning (262k ctx) |
| Value | deepseek-v4-flash-0731 | 1M ctx reasoning at low cost |

**Recommendation**: `saia/best-for-reasoning` or `saia/qwen3.5-397b-a17b`

### Image/Video Analysis
| Model | Capabilities | Cost |
|-------|--------------|------|
| gemma-4-31b-it | Text+image (256k ctx) | Low |
| qwen3-omni-30b-a3b-instruct | Text+image+audio (256k ctx) | Low |
| qwen3.6-35b-a3b | Text+image, reasoning (262k ctx) | High |
| mistral-large-4-1t-a52b | Text+image, reasoning (1M ctx) | High |
| deepseek-v4.1-flash-1017 | Text+image, reasoning (~1M ctx) | Low |

**Recommendation**: `saia/best-for-vision` (qwen3.8-27b)

### Document Analysis
| Priority | Model | Context | Reason |
|----------|-------|---------|--------|
| Quality | qwen3.5-397b-a17b | 256k | Best understanding |
| Context | glm-5.3-flash | 1M | Largest context window |
| Speed | deepseek-v4-flash-0731 | 1M | 1M ctx with fast reasoning |

**Recommendation**: `saia/glm-5.3-flash` or another 1M-context model

### Budget Tasks
| Model | Use Case |
|-------|----------|
| meta-llama-3.1-8b-instruct | Quick edits, simple tasks (128k ctx) |
| gemma-4-31b-it | Vision + general chat (256k ctx) |

**Recommendation**: `saia/budget` or `saia/fastest`

## Response Template

```
🎯 Recommended Model: saia/<model-name>

Based on your task (<task-type>) and priority (<priority>):

✓ Why this model:
  - <reason 1>
  - <reason 2>
  - <reason 3>

💰 Cost: $X/1k tokens
⏱️  Latency: <fast/moderate/slow>
📏 Context: <context-size> tokens

🔧 Command: /model saia/<model-name>
```

## Alternative Options

Also show 1-2 alternative models with brief rationale.
