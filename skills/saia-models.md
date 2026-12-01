---
name: saia-models
description: SAIA (Academic Cloud Hessen) models available via this plugin.
---

# SAIA Academic Cloud Models

This plugin registers the SAIA provider with 14 models hosted on the Academic Cloud Hessen infrastructure.

> **Auto-Sync:** Models are automatically fetched from the SAIA API. Run `./scripts/sync-saia-models.sh` to update.

## Available Models

### Reasoning

| Model ID | Name | Ctx | Out | Vision | Modalities |
|----------|------|-----|-----|--------|------------|
| `saia/deepseek-v4-flash-0731` | DeepSeek V4 Flash | 1M | 32K | — | text |
| `saia/deepseek-v4.1-flash-1017` | DeepSeek V4.1 Flash | 1048576 | 32K | 🖼 | text + 🖼 |
| `saia/glm-5.3` | GLM 5.3 | 1M | 32K | — | text |
| `saia/glm-5.3-flash` | GLM 5.3 Flash | 1M | 32K | 🖼 | text + 🖼 |
| `saia/mistral-large-4-1t-a52b` | Mistral Large 4 1T | 1048576 | 32K | 🖼 | text + 🖼 |
| `saia/qwen3.5-397b-a17b` | Qwen3.5 397B | 256K | 32K | 🖼 | text + 🖼 |
| `saia/qwen3.6-35b-a3b` | Qwen3.6 35B | 262K | 16K | 🖼 | text + 🖼 |
| `saia/qwen3.8-27b` | Qwen3.8 27B | 262K | 32K | 🖼 | text + 🖼 |

### Agentic

| Model ID | Name | Ctx | Out | Vision | Modalities |
|----------|------|-----|-----|--------|------------|
| `saia/glm-5.3` | GLM 5.3 | 1M | 32K | — | text |
| `saia/glm-5.3-flash` | GLM 5.3 Flash | 1M | 32K | 🖼 | text + 🖼 |
| `saia/mistral-large-4-1t-a52b` | Mistral Large 4 1T | 1048576 | 32K | 🖼 | text + 🖼 |

### Coder

| Model ID | Name | Ctx | Out | Vision | Modalities |
|----------|------|-----|-----|--------|------------|
| `saia/qwen3-coder-next` | Qwen3 Coder Next | 256K | 16K | — | text |

### Vision

| Model ID | Name | Ctx | Out | Vision | Modalities |
|----------|------|-----|-----|--------|------------|
| `saia/gemma-4-31b-it` | Gemma 4 31B | 256K | 8K | 🖼 | text + 🖼 |
| `saia/qwen3-omni-30b-a3b-instruct` | Qwen3 Omni 30B | 256K | 4K | 🖼 | text + 🖼 + 🔊 |

### General

| Model ID | Name | Ctx | Out | Vision | Modalities |
|----------|------|-----|-----|--------|------------|
| `saia/eurollm-22b-instruct-2512` | EuroLLM 22B | 32K | 8K | — | text |
| `saia/meta-llama-3.1-8b-instruct` | Meta Llama 3.1 8B | 128K | 4K | — | text |
| `saia/qwen3-30b-a3b-instruct-2507` | Qwen3 30B A3B | 256K | 16K | — | text |

## Quick Switch

### Model Aliases (Recommended)

```bash
# Best for coding
/model saia/best-for-coding

# Best quality / reasoning
/model saia/best-quality
/model saia/best-for-reasoning

# Best for vision
/model saia/best-for-vision

# Best for agentic tasks
/model saia/best-for-agentic

# Fastest response
/model saia/fastest

# Fastest reasoning
/model saia/fastest-reasoning

# Budget/cost-effective
/model saia/budget
```

### Specific Models

```bash
# Flagship reasoning
/model saia/deepseek-v4-flash-0731

# Code-specialized
/model saia/qwen3-coder-next

# Fast & lightweight
/model saia/deepseek-v4-flash-0731

# Vision (image input)
/model saia/qwen3.6-35b-a3b

# Budget (cheapest)
/model saia/deepseek-v4-flash-0731
```

## Rate Limits

SAIA enforces: **30 requests/min · 200/hour · 1,000/day · 3,000/month**

Check remaining quota at [SAIA dashboard](https://chat-ai.academiccloud.de).

## API Key

The API key is resolved from `auth.json` (`saia` key), `$SAIA_API_KEY` environment variable, or `/login saia`.

Set it via:
```bash
/login saia
```

Or add to `auth.json`:
```json
{
  "saia": { "type": "api_key", "key": "your-key" }
}
```
