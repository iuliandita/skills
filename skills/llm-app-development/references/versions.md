---
checked_at: "2026-10-02"
checked_by: "migration"
pins:
  - tool: "Claude Fable 5.2"
    version: "claude-fable-5-2"
    source: "https://platform.claude.com/docs/en/models/fable-5-2/overview"
  - tool: "Claude Fable 5.1"
    version: "claude-fable-5-1"
    source: "https://platform.claude.com/docs/en/about-claude/models/overview"
  - tool: "Claude Opus 5.6"
    version: "claude-opus-5-6"
    source: "https://platform.claude.com/docs/en/models/opus-5-6/overview"
  - tool: "Claude Sonnet 5.6"
    version: "claude-sonnet-5-6"
    source: "https://platform.claude.com/docs/en/models/sonnet-5-6/overview"
  - tool: "Claude Opus 5.5"
    version: "claude-opus-5-5"
    source: "https://platform.claude.com/docs/en/about-claude/models/overview"
  - tool: "Claude Sonnet 5.5"
    version: "claude-sonnet-5-5"
    source: "https://platform.claude.com/docs/en/models/sonnet-5-5/migration-guide"
  - tool: "Claude Haiku 5.5"
    version: "claude-haiku-5-5"
    source: "https://platform.claude.com/docs/en/models/haiku-5-5/whats-new-haiku-5-5"
  - tool: "OpenAI GPT-6.3 Astra"
    version: "gpt-6.3-astra"
    source: "https://developers.openai.com/api/docs/models/gpt-6.3-astra"
  - tool: "OpenAI GPT-6.1 Terra"
    version: "gpt-6.1-terra"
    source: "https://developers.openai.com/api/docs/models/gpt-6.1-terra"
  - tool: "OpenAI GPT-6.2 Astra"
    version: "gpt-6.2-astra"
    source: "https://developers.openai.com/api/docs/models/gpt-6.2-astra"
  - tool: "OpenAI GPT-6.2 Sol"
    version: "gpt-6.2-sol"
    source: "https://developers.openai.com/api/docs/models/gpt-6.2-sol"
  - tool: "OpenAI GPT-6.1 Sol"
    version: "gpt-6.1-sol"
    source: "https://developers.openai.com/api/docs/models/gpt-6.1-sol"
  - tool: "OpenAI GPT-6 Luna"
    version: "gpt-6-luna"
    source: "https://developers.openai.com/api/docs/models"
  - tool: "DeepSeek Flash"
    version: "deepseek-flash"
    source: "https://api-docs.deepseek.com/guides/thinking_mode"
  - tool: "Anthropic Python SDK"
    version: "2.25.0"
    source: "https://github.com/anthropics/anthropic-sdk-python/releases"
  - tool: "Anthropic TS SDK"
    version: "1.25.0"
    source: "https://github.com/anthropics/anthropic-sdk-typescript/releases"
  - tool: "Claude Agent SDK (TS)"
    version: "0.3.288"
    source: "https://github.com/anthropics/claude-agent-sdk-typescript/releases"
  - tool: "OpenAI Python SDK"
    version: "3.24.0"
    source: "https://github.com/openai/openai-python/releases"
  - tool: "OpenAI Agents SDK"
    version: "0.23.1"
    source: "https://github.com/openai/openai-agents-python/releases"
  - tool: "Vercel AI SDK"
    version: "7.0.127"
    source: "https://github.com/vercel/ai/releases"
  - tool: "LangChain"
    version: "1.4.3"
    source: "https://github.com/langchain-ai/langchain/releases"
  - tool: "LangGraph"
    version: "1.2.12"
    source: "https://github.com/langchain-ai/langgraph/releases"
  - tool: "LlamaIndex"
    version: "0.14.25"
    source: "https://github.com/run-llama/llama_index/releases"
  - tool: "Transformers"
    version: "5.18.0"
    source: "https://github.com/huggingface/transformers/releases"
  - tool: "vLLM"
    version: "0.32.0"
    source: "https://github.com/vllm-project/vllm/releases"
  - tool: "Ollama"
    version: "0.35.1"
    source: "https://github.com/ollama/ollama/releases"
  - tool: "pgvector (extension)"
    version: "0.8.7"
    source: "https://github.com/pgvector/pgvector/releases"
  - tool: "Qdrant"
    version: "1.19.1"
    source: "https://github.com/qdrant/qdrant/releases"
  - tool: "Pinecone (Python)"
    version: "10.0.0"
    source: "https://github.com/pinecone-io/pinecone-python-client/releases"
  - tool: "ChromaDB"
    version: "1.5.9"
    source: "https://github.com/chroma-core/chroma/releases"
  - tool: "promptfoo"
    version: "0.123.1"
    source: "https://github.com/promptfoo/promptfoo/releases"
---

# AI/ML target versions

Pins referenced by `../SKILL.md`. The frontmatter lists model IDs and SDK/runtime versions; tables carry the detail.

Refreshed 2026-10-02 against provider docs, PyPI, npm, GitHub releases,
and GitHub Security Advisories; Haiku 5.5 added 2026-10-08; Fable 5.2, Opus 5.6,
Sonnet 5.6, GPT-6.3 Astra, and GPT-6.1 Terra added and Anthropic SDKs rechecked 2026-12-23.
Verify current releases before pinning.

## Contents

- Model families
- Claude 5-series migration
- GPT-6 family migration
- SDKs, runtimes, and tooling
- Security update (checked 2026-10-28)

## Model families

Model IDs, prices, context windows, effort levels, and lifecycle status rechecked 2026-10-02
against the Anthropic, OpenAI, and DeepSeek model, pricing, and deprecation pages, except rows added
later (see above). Prices are USD per million input/output tokens.

| Provider | Tier | Model ID | Notes |
|----------|------|----------|-------|
| Anthropic | Frontier | [`claude-fable-5-2`](https://platform.claude.com/docs/en/models/fable-5-2/overview) | Released 2026-11-09; $8/$40, 1M ctx, 128K output. Effort `low`..`max`, default `high`. Use when Opus 5.6 at higher effort still falls short |
| Anthropic | Flagship | [`claude-opus-5-6`](https://platform.claude.com/docs/en/models/opus-5-6/overview) | Released 2026-12-21; $4/$20, 1M ctx, 128K output. Effort `low`..`max`, default `medium`; thinking always on. Requires 30-day data retention |
| Anthropic | Balanced | [`claude-sonnet-5-6`](https://platform.claude.com/docs/en/models/sonnet-5-6/overview) | Released 2026-12-21; $2/$10, 1M ctx, 128K output. Effort `low`..`max`, default `medium`; thinking always on |
| Anthropic | Previous gen | `claude-fable-5-1` | $10/$50, 1M ctx, effort default `high` |
| Anthropic | Previous gen | `claude-opus-5-5` | $4/$20, 1M ctx, effort default `medium`; thinking always on, no retention requirement |
| Anthropic | Previous gen | `claude-sonnet-5-5` | $2/$10, 1M ctx, effort default `high`; the only model that accepts `thinking: {type: "between_tools"}` |
| Anthropic | Fast | `claude-haiku-5-5` | Released 2026-10-07 (checked 2026-10-08); $0.10/$0.50 up to 100K input tokens, $0.50/$2.50 above. 1M ctx, 128K output, cutoff Jun 2026. Effort `low`..`max`, default `medium`; adaptive thinking on by default |
| Anthropic | Superseded (retiring) | `claude-haiku-4-5` | Do not use in new code; migrate to `claude-haiku-5-5`, which is cheaper and more capable. $1/$5, 200K ctx, no effort control. Alias of `claude-haiku-4-5-20251001`. Still callable; retirement not sooner than 2026-10-15 |
| Anthropic | Limited | [`claude-mythos-5-2`](https://platform.claude.com/docs/en/models/mythos-5-2/overview) | Same model and price as Fable 5.2, for verified organizations only |
| OpenAI | Apex | [`gpt-6.3-astra`](https://developers.openai.com/api/docs/models/gpt-6.3-astra) | [Released 2026-12-11](https://developers.openai.com/api/docs/changelog); $8/$40, 1,050,000 ctx, 128,000 output. Effort `low`..`max`; text, image, and audio input |
| OpenAI | Flagship | [`gpt-6.2-sol`](https://developers.openai.com/api/docs/models/gpt-6.2-sol) | $2/$10, 1,050,000 ctx, 128,000 output; `none` rejected |
| OpenAI | Balanced | [`gpt-6.1-terra`](https://developers.openai.com/api/docs/models/gpt-6.1-terra) | $1/$5, 1,050,000 ctx, 128,000 output. Effort `none`..`max`, default `medium` |
| OpenAI | Previous gen | `gpt-6.2-astra`, `gpt-6-astra` | $8/$40 and $10/$50; `none` rejected |
| OpenAI | Previous gen | `gpt-6.1-sol` | $2/$10; effort `low`..`max`, default `medium` |
| OpenAI | Cost tier | `gpt-6-luna` | $0.10/$0.50, effort `none`..`max`, default `medium`; `minimal` is not a listed level. Chat Completions tools only at `none` |
| OpenAI | Previous gen | `gpt-5.6-sol`, `gpt-5.6-terra`, `gpt-5.6-luna` | Still listed, no deprecation notice. `gpt-5.6` routes to Sol |
| DeepSeek | Fast | `deepseek-flash` | V4.1 Flash; legacy `deepseek-v4-flash` routes to it. Thinking on by default, `reasoning_effort` `low`/`high`/`max`, default `high` |

Sonnet 5.5 and Sonnet 5 remain explicit safeguard fallbacks, not defaults for new examples. Previous
GPT-6 Sol (`gpt-6-sol`) remains a separate model; its old effort controls do not transfer to 6.1 or 6.2.

Availability: Anthropic lists Fable 5, Opus 5, Opus 4.8/4.7/4.6/4.5, and Sonnet 5/4.6 as legacy
but still available, so they still resolve; target the current tier in new code. `claude-sonnet-4-5-20250929` was [retired 2026-11-30](https://platform.claude.com/docs/en/about-claude/model-deprecations)
(replacement `claude-sonnet-5-6`). `gpt-4o` and `gpt-4o-mini` [shut down 2027-01-14](https://developers.openai.com/api/docs/deprecations)
(replacement `gpt-6-luna`). Every
Claude ID is a pinned snapshot; do not append a dated suffix to Claude 4.6+ IDs: a guessed
suffix like `claude-sonnet-4-6-20250514` returns a 404.

## Claude 5-series migration

Checked 2026-12-23 against the [Opus 5.6](https://platform.claude.com/docs/en/models/opus-5-6/migration-guide) and
[Sonnet 5.6](https://platform.claude.com/docs/en/models/sonnet-5-6/migration-guide) migration guides. Both models:

- Thinking cannot be turned off. Omit `thinking` or send `{type: "adaptive"}`; `disabled`,
  `between_tools`, and `budget_tokens` return 400 at every effort level. Routes that
  ran without it start at `low` effort with about 1,024 more `max_tokens` (16,000 for agents). Effort
  is recalibrated and defaults to `medium` (Sonnet 5.5: `high`); set it and re-run baselines.
- `max_tokens` caps thinking plus text. Select blocks by `type`; `content[0].text` breaks.
- When thinking blocks are sent back, any change to the system prompt, tools, or an earlier message
  [returns 400 by default](https://platform.claude.com/docs/en/build-with-claude/preserved-thinking/prefix-checks);
  5.5 models might accept it. Return each assistant turn unchanged, empty thinking blocks
  included, and put updates in a new message. Leaving out all thinking, or only the oldest or newest,
  is allowed; a gap is not. `prefix_mismatch_behavior: "drop_block"` (beta) is a stopgap.
- Their thinking blocks work only in the producing or a linked account, and
  [no earlier model reads them](https://platform.claude.com/docs/en/build-with-claude/preserved-thinking#which-model-switches-keep-reasoning).
  Opus 5.6 reads Sonnet 5.6's, not the reverse. Unreadable blocks are dropped with no error, so
  keep sending the full history after a model switch.
- Forced `tool_choice` (`any`/`tool`), `temperature`/`top_p`/`top_k`, and assistant prefill return 400.
  Use `auto` plus strict tools and handle no-call replies, or `output_config.format` for extraction.
- Structured outputs and strict tools can stop with
  [`schema_enforcement_failed`](https://platform.claude.com/docs/en/build-with-claude/structured-outputs/troubleshooting#schema-enforcement-failed)
  (an error on Amazon Bedrock): discard the response, run no tool calls, and bound
  retries. Nonstandard schema keywords such as `nullable` return 400.
- Refusals return HTTP 200 with `stop_reason: "refusal"`. Another model answers only if the request
  opts in with [`fallbacks`](https://platform.claude.com/docs/en/build-with-claude/refusals-and-fallback/server-side-fallback) (beta);
  `"default"` picks an older model by refusal category, and some categories have none.
- Progress notes between tool calls arrive in `thinking` blocks, empty unless `display` is set.
- Computer use needs `computer_toolset_20260801` on every platform. The 300K batch output header has
  no effect. Sonnet 5.6 rejects Sonnet 5.5 and Opus 4.8 as advisors.
- [Prices](https://platform.claude.com/docs/en/about-claude/pricing) match 5.5. Cache read/5m write/1h write per MTok: Opus
  $0.20/$5/$8, Sonnet $0.10/$2.50/$4. The minimum cacheable prefix is 512 tokens.

Opus 5.6 and Fable 5.x [require 30-day data retention](https://platform.claude.com/docs/en/manage-claude/api-and-data-retention#model-specific-data-retention-requirements)
unless Anthropic allows the organization zero data retention; otherwise the Claude API
returns 400. Sonnet 5.6 and the 5.5 models have no such rule.

[Fable 5.2](https://platform.claude.com/docs/en/models/fable-5-2/whats-new-fable-5-2) follows the same thinking, history-edit, and forced-tool rules. Besides
Mythos 5.2, only Opus 5.6 reads its thinking blocks. As an executor it accepts only itself or Mythos 5.2 as advisor.

Haiku 4.5 to Haiku 5.5, checked 2026-10-08 against
[what's new in Haiku 5.5](https://platform.claude.com/docs/en/models/haiku-5-5/whats-new-haiku-5-5):

- `budget_tokens`, non-default `temperature`/`top_p`/`top_k`, and assistant prefill now return
  errors. On API 2026-10-21 (Python SDK 2.x / TS 1.x), sending them at all returns 400. Use
  effort and adaptive thinking; end `messages` with a user turn.
- Thinking is on by default and counts toward `max_tokens`, so small limits can stop after a
  `thinking` block. Select blocks by `type`. `thinking: {type: "disabled"}` works only at
  `high` effort or below; `xhigh`/`max` return 400.
- The newer tokenizer counts about 30% more tokens for the same text than Haiku 4.5. Recount
  prompts, `max_tokens`, and cost estimates before comparing prices.
- Handle `stop_reason: "refusal"`; there is no server-side fallback. Computer use needs
  `computer_toolset_20260801` instead of `computer_20250124`.
- At `low` effort it skips searches, stops early in long agent prompts, and skips verification
  more often. Pass the current date for search tasks. If a task needs `xhigh`/`max`, compare
  cost and quality against Sonnet 5.6 at lower effort
  ([prompting guide](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-haiku-5-5)).
- In Claude Code, the `haiku` alias resolves to Haiku 5.5 only on the Anthropic API. Bedrock,
  Google Cloud, Microsoft Foundry, and Claude Platform on AWS still resolve it to Haiku 4.5
  ([model config](https://code.claude.com/docs/en/model-config)). Check that provider's Haiku 5.5
  availability and pin its model ID explicitly instead of relying on the alias.

DeepSeek thinking mode ignores `temperature`; with `tools`, pass `reasoning_content` back on
every later request ([thinking mode](https://api-docs.deepseek.com/guides/thinking_mode)).

## GPT-6 family migration

Checked 2026-12-23 against the [6.3](https://developers.openai.com/api/docs/guides/latest-model/gpt-6.3-astra) and
[6.2](https://developers.openai.com/api/docs/guides/latest-model/gpt-6.2-astra) guides, model pages, and [pricing](https://developers.openai.com/api/docs/pricing).

- 6.2 to 6.3 Astra: most settings, tools, and effort carry over. Remove `reasoning.mode: "pro"` and
  change `service_tier: "ultrafast"` to `"fast"`; 6.3 supports neither. Omit effort when using
  persistent reasoning (beta).
- Use Responses for tools; Chat Completions on 6.1, 6.2, and 6 Astra has no tools. Map
  `input`, `max_output_tokens`, and `output_text`, not only the model ID.
- Start `none`/`minimal` migrations at `low`; otherwise keep the effective effort for the baseline.
- Remove `temperature`, `top_p`, and `top_logprobs`; in Responses also remove
  `message.output_text.logprobs` from `include`, in Chat Completions `logprobs`.
- From 6.2 on, Responses appends top-level `instructions` after `input`; put reusable instructions in
  the first `developer` message for caching. Prefix edits, certain model changes, or a change of user
  or organization drop reasoning items, so keep the prefix unchanged.
- Above 272K input tokens the full request costs 2x input/cache and 1.5x output. Cache reads/30-minute
  writes per MTok: Astra 6.3 $0.40/$10, Sol 6.2 $0.10/$2.50. From GPT-5.5 or earlier, replace
  `prompt_cache_retention` with `prompt_cache_options.ttl` set to `"30m"`.
- Handle incomplete responses, refusals, and empty text. Preserve output items, including reasoning,
  with tool results; see the [Responses example](llm-patterns.md#openai-responses-python)
  and the [function-calling guide](https://developers.openai.com/api/docs/guides/function-calling).

## SDKs, runtimes, and tooling

| Component | Version | Notes |
|-----------|---------|-------|
| Anthropic Python SDK | 2.25.0 | 2.24.0 added the 5.6 models. 2.0.0 switched to API 2026-10-21: temperature/top_p/top_k removed (400), MessageParam is a per-role union; on Bedrock only Claude 4.7+ supports it. |
| Anthropic TS SDK | 1.25.0 | 1.24.0 added the 5.6 models. 1.0.0 switched to API 2026-10-21 (same breaking changes); upgrade @anthropic-ai/bedrock-sdk / vertex-sdk / foundry-sdk to v1 together |
| Claude Agent SDK (TS) | 0.3.288 | Programmatic agent building with Claude Code capabilities |
| OpenAI Python SDK | 3.24.0 | Major release; GPT-6/GPT-5.6 models and Responses API |
| OpenAI Agents SDK | 0.23.1 | Multi-agent orchestration, tracing, sessions |
| Vercel AI SDK | 7.0.127 | Node.js 22+ and ESM required; agents, workflows, telemetry, multimodal APIs |
| LangChain | 1.4.3 | Review integration compatibility |
| LangGraph | 1.2.12 | Stateful agent graphs, cycles, persistence |
| LlamaIndex | 0.14.25 | RAG framework, 300+ integrations |
| Transformers | 5.18.0 | Model inference, fine-tuning, PyTorch 2.5+ required |
| vLLM | 0.32.0 | Floor for the high-severity fixes listed under Security update below; review release notes before upgrading multi-tenant deployments |
| Ollama | 0.35.1 | Do not trust unreviewed GGUF files; see the advisory qualification below |
| pgvector (extension) | 0.8.7 | PostgreSQL extension, not the `pgvector` Python client; HNSW + IVFFlat |
| Qdrant | 1.19.1 | Self-hosted vector DB, hybrid search |
| Pinecone (Python) | 10.0.0 | Major release; review migration notes before upgrading |
| ChromaDB | 1.5.9 | Lightweight vector DB, local-first |
| promptfoo | 0.123.1 | LLM eval framework, red teaming |

## Security update (checked 2026-10-28)

- vLLM 0.30.0 passes untrusted image bytes to Pillow format autodetection, so EPS reaches host Ghostscript ([GHSA-h3rc-j82p-2c3h](https://github.com/vllm-project/vllm/security/advisories/GHSA-h3rc-j82p-2c3h), high); fixed in 0.32.0, which also fixes GHSA-6757-hggm-hp2w (0.31.0 fixed GHSA-h3rc-6mm3-gc2m and GHSA-823j-m4cj-hmjf). Also remove Ghostscript from inference images.
- vLLM versions before 0.28.0 are affected by [LlavaOnevision2 model-code execution despite `trust_remote_code=False`](https://github.com/vllm-project/vllm/security/advisories/GHSA-3c86-2m5g-59q7) and [embedding/pooling input denial of service](https://github.com/vllm-project/vllm/security/advisories/GHSA-25q3-v2hm-8vpf). Both are fixed in 0.28.0; retain reviewed model sources and revisions after patching.
- [CVE-2026-65315](https://github.com/advisories/GHSA-9hhj-2jwx-r87p) describes Ollama GGUF allocation denial of service. The retrieved advisory has unknown affected/patched release ranges; do not infer that 0.35.1 fixes it. Restrict model upload/create/pull access and accept only reviewed model files while checking publisher remediation.
