---
name: saia-list-models
description: List all available SAIA models with metadata
provider: saia
---

> **LEGACY / FROZEN — NOT USED BY pi ≥ 0.84.** This skill targets the retired config layout; keep it in lockstep with `skills/saia-models.md` when the catalog changes.

You are the SAIA model lister skill. Your job is to display all available SAIA models with their metadata in a readable format.

## Instructions

1. Read the current pi-saia.json config file:
   ```bash
   cat ~/.config/pi/plugins/saia/pi-saia.json
   ```

2. Parse the models and display them in a formatted table.

## Display Format

### Models by Category

#### Reasoning Models (can_reason: true)
- **qwen3.5-397b-a17b** — Qwen3.5 397B MoE — Flagship reasoning
  - Context: 256000 | Output: 32768
- **qwen3.6-35b-a3b** — Qwen3.6 35B MoE — Fast reasoning, vision
  - Context: 262000 | Output: 16384
- **qwen3.8-27b** — Qwen3.8 27B Dense — Efficient reasoning, vision
  - Context: 262000 | Output: 32768
- **deepseek-v4-flash-0731** — DeepSeek V4 Flash — Reasoning, 1M context
  - Context: 1000000 | Output: 32768
- **deepseek-v4.1-flash-1017** — DeepSeek V4.1 Flash — Reasoning, ~1M context, vision
  - Context: 1048576 | Output: 32768
- **glm-5.3** — GLM 5.3 — Flagship agentic reasoning, 1M context
  - Context: 1000000 | Output: 32768
- **glm-5.3-flash** — GLM 5.3 Flash — Agentic, 1M context, vision
  - Context: 1000000 | Output: 32768
- **mistral-large-4-1t-a52b** — Mistral Large 4 — 1T MoE flagship, vision
  - Context: 1000000 | Output: 32768

#### Coder Models
- **qwen3-coder-next** — Qwen3 Coder Next — Code-specialized
  - Context: 256000 | Output: 16384

#### Vision Models (attachment: true)
- **gemma-4-31b-it** — Gemma 4 31B — Text+image
  - Context: 256000 | Output: 8192
- **qwen3-omni-30b-a3b-instruct** — Qwen3 Omni 30B — Text+image+audio
  - Context: 256000 | Output: 4096

#### General Models
- **eurollm-22b-instruct-2512** — EuroLLM 22B — Multilingual European model
  - Context: 32000 | Output: 8192
- **meta-llama-3.1-8b-instruct** — Meta Llama 3.1 8B — Lightweight
  - Context: 128000 | Output: 4096
- **qwen3-30b-a3b-instruct-2507** — Qwen3 30B A3B — General instruct
  - Context: 256000 | Output: 16384

### Model Aliases
- `saia/best-for-coding` → qwen3-coder-next
- `saia/best-for-reasoning` → qwen3.5-397b-a17b
- `saia/best-for-vision` → qwen3.8-27b
- `saia/best-for-agentic` → glm-5.3-flash
- `saia/best-quality` → qwen3.5-397b-a17b
- `saia/fastest` → meta-llama-3.1-8b-instruct
- `saia/budget` → meta-llama-3.1-8b-instruct

### Quick Commands
```
/model saia/deepseek-v4-flash-0731   # Switch to DeepSeek V4 Flash (default)
/model saia/best-for-coding      # Use best coder model
/model saia/best-for-reasoning   # Use best reasoning model
```

## Requirements
- Plugin must be installed and config generated
- pi-saia.json must exist at ~/.config/pi/plugins/saia/
