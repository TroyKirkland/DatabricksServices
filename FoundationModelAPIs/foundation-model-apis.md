# Foundation Model APIs (FMAPI)

## Level 100 — What it is

FMAPI is **Databricks-hosted foundation models** — open-source and (via partner integrations) Anthropic Claude — served behind Mosaic AI Model Serving with two billing modes. You get LLMs, embedding models, and reranking models directly inside your Databricks workspace without negotiating a separate vendor contract for the OSS lineup.

- **Hosted models**: Llama family, Mistral, GTE embeddings, plus partner models (Claude via Databricks).
- **Two billing modes**: pay-per-token (shared infra) and provisioned throughput (dedicated capacity).
- **Same surface as any Model Serving endpoint**: REST API, `ai_query`, MLflow deployments client.

## Level 200 — The product surface

- **Models** (subject to availability per region):
  - Chat/text: Llama 3.x and successors (8B, 70B class), Mistral variants, DBRX (legacy).
  - Embeddings: `databricks-gte-large-en`, BGE variants.
  - Reranking: rerank models for hybrid retrieval pipelines.
  - Partner: Claude available on Databricks where contracts permit.
- **Pay-per-token** — shared endpoint; charge per (input + output) token. Lowest barrier; subject to global rate limits.
- **Provisioned throughput** — reserved capacity in tokens-per-second; predictable latency, no cold start, fixed-ish cost.
- **Endpoints** — each model has a stable endpoint name (e.g., `databricks-meta-llama-3-x-instruct`).
- **Routing through Mosaic AI Gateway** for policy + observability.
- **Access**: workspace OAuth; UC governance on the endpoint.

## Level 300 — Architecture

```
[Caller (DBSQL ai_query / app / notebook)]
        │
        ▼
[FMAPI endpoint = Mosaic AI Model Serving endpoint]
        ├─ Pay-per-token  → multi-tenant inference pool (cold start avoided by global warm)
        └─ Provisioned    → dedicated replicas for the workspace (no cold start)
        │
        ▼
[Token meter] ──► system.serving.endpoint_usage
        │
        ▼
[Response]
```

- **Pay-per-token** runs on Databricks' multi-tenant inference pool; warm pool keeps cold-start invisible.
- **Provisioned throughput** runs dedicated replicas; you pre-commit to tokens-per-second.
- **Gateway integration** adds policy, payload tables, fallback.

## Level 400 — Deep internals

### Pay-per-token mode

- Shared infrastructure, billed per million tokens (input + output, model-specific rates).
- Global rate limits apply across all workspaces; bursts can hit ceiling.
- Cold start is hidden by Databricks-managed warm pool.
- Best for prototyping, low-volume production, or bursty workloads.

### Provisioned throughput mode

- Specify `provisioned_throughput` tokens/s when creating endpoint.
- Dedicated replicas allocated; cost is per replica-hour, not per token (within capacity).
- No cold start; latency stable.
- Best for high-volume steady-state production or strict latency SLAs.
- Capacity is configurable; up/down within capacity limits of the model class.

### Performance characteristics

- Time-to-first-token: model-dependent; small models (8B) sub-second, large models (70B+) seconds.
- Output token rate: tens to hundreds of tokens/s per replica.
- Throughput scaling: provisioned scales linearly with replica count up to model class limits.

### Model lifecycle

- Databricks introduces and retires models with notice; check release notes.
- Each model has a stable endpoint name + version suffix; older versions may be archived.
- New model rollouts may be gated by region.

### Embedding models

- `databricks-gte-large-en`: 1024-dim general-text embeddings. Used by Vector Search and Agent Bricks defaults.
- Pay-per-token billing per input token.
- Provisioned throughput available for high-volume indexing.

### Function calling and tools

- Llama 3.x supports function/tool calling in the chat API; Databricks endpoint surfaces the same schema.
- Use `ai_query` with structured outputs in DBSQL or the Python client.

### Streaming

- SSE supported on chat endpoints.
- Latency benefits for interactive UX; combine with Gateway final-guardrail at end-of-stream.

### Cost attribution

- `system.serving.endpoint_usage` exposes per-endpoint token counts.
- Join with `system.billing.list_prices` for $/token.
- Payload tables (Gateway) give per-call detail.

### Limits / realities

- Pay-per-token has per-workspace and global rate limits; failures during big bursts.
- Provisioned throughput requires commit; can't undo a 24-hour reservation instantly.
- Some advanced model features (multimodal, vision) availability depends on the specific model.
- Cross-region availability: not all models in all regions.
- Token counts include both input and output; long prompts + verbose responses get expensive.
- Context window varies by model; check before relying on long-context behaviour.

### Mental model

FMAPI is **"OpenAI-style hosted LLMs, but governed inside Databricks"**. Pay-per-token = OpenAI-pricing-equivalent shared infra. Provisioned throughput = dedicated capacity for production. Treat as a building block for higher-level products (Agent Bricks, Genie, `ai_query`).

---

## Anti-patterns — where you should not use FMAPI

- **Real-time hard-latency requirements (under 100ms).** FMAPI is hundreds of ms+; for sub-100ms use specialised in-process models.
- **Pay-per-token for steady-state high-volume.** Provisioned cheaper at scale; switch when usage stabilises.
- **Provisioned throughput for bursty / unpredictable usage.** You'll pay for unused capacity. Pay-per-token is better.
- **Long-context use cases without verifying model context window.** Context window is per-model.
- **Multimodal use cases that aren't supported by hosted models.** Some require external models via Gateway.
- **Treating FMAPI as a model registry.** Models are managed by Databricks; you don't fine-tune them in-place (you'd register a fine-tune as a separate custom served entity).
- **Inferring at speed not capped by model class.** A 70B model is what it is; bigger compute doesn't speed up generation per token.
- **Without payload sampling on Gateway.** High-volume logging explodes storage.
- **As the only model option in a vendor-neutral architecture.** Have a fallback model (different provider) for outages.
- **For deterministic outputs.** Temperature can be 0 but model updates change behaviour subtly.

## Weaknesses — areas FMAPI does not do well

- **Model selection is curated, not exhaustive.** Some niche open-source models aren't hosted.
- **Pay-per-token rate limits surface as failures.** Need retry logic; Gateway helps.
- **Provisioned throughput commit periods.** Adjusting is non-instant.
- **No first-class fine-tuning on hosted models.** Fine-tune externally or use custom model serving.
- **Region availability gaps.** Some models / sizes only in certain regions.
- **Cost prediction tooling is OK, not great.** Estimating monthly $ requires historical usage analysis.
- **Streaming + structured outputs interaction can be tricky.** Function calling + SSE has edge cases.
- **Context window evolution.** Model upgrades can change defaults; pin client-side params.
- **Custom system prompts limited per model.** Some chat templates are fixed.
- **Multimodal coverage uneven.** Vision/audio less mature than text.
- **Tokenizer mismatches.** Counts in `system.serving.endpoint_usage` may differ slightly from third-party token counters.
- **Latency variability under load.** Even provisioned can show spikes during scale-up.

---

## Sources

- [Foundation Model APIs docs](https://docs.databricks.com/aws/en/machine-learning/foundation-models/)
- [Pay-per-token](https://docs.databricks.com/aws/en/machine-learning/foundation-models/pay-per-token)
- [Provisioned throughput](https://docs.databricks.com/aws/en/machine-learning/foundation-models/provisioned-throughput)
- [Supported models](https://docs.databricks.com/aws/en/machine-learning/foundation-models/supported-models)
- [Glossary](../Glossary/glossary.md)
