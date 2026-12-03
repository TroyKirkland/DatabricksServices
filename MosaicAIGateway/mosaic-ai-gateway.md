# Unity Gateway (formerly Mosaic AI Gateway)

## Level 100 — What it is

Unity Gateway (previously called Mosaic AI Gateway; renamed as of late 2026) is a **policy and observability layer** in front of model endpoints, AI agents, MCP servers, **and coding agents** (Claude Code, Codex, Cursor). It centralises rate limits, budget/spend management, PII detection, payload logging, fallback routing, smart routing, and cost tracking — so apps call one governed endpoint regardless of the underlying model or agent. The management surface (model services, provider services, MCP services) is now a **GA API** across the CLI, SDKs, and Terraform. It is also the control point for how agents reach **[[glossary:Genie Ontology]]** and the Genie One MCP server (connections, budgets, guardrails, audit). *Updated 2026-12-03.*

- **One pane** for many models and agents (Databricks FMAPI — GPT, Claude, Gemini, Llama, and more — plus external BYOK endpoints, custom models, AI agents, and terminal coding agents).
- **Governance**: rate limits per identity, budget caps, PII redaction, audit, payload tables; extends to runtime interactions between models, agents, MCP servers, tools, and coding-agent sessions.
- **Resilience**: fallback routing, retry, traffic split, smart routing.
- **Smart routing** (Beta): automatic model selection for coding-agent **subagents** to optimise cost without sacrificing quality; external models supported since Nov 2026.
- **Spend management**: budgets (now with **daily per-user thresholds** and covering **AI Functions** spend), a Usage Dashboard, **Insights reports** (Beta: agent usage + wasted tokens), a Spend Status API, and the `ug` CLI for connecting and metering coding agents and desktop work agents.

## Level 200 — The product surface

- **Gateway-enabled endpoint** — a Model Serving endpoint with Unity Gateway features turned on. Per-endpoint or workspace-wide.
- **Rate limits** — by identity, by endpoint, by token usage. Configurable per role.
- **Budget management** — caps on spend per endpoint or principal alongside rate limits. **Daily per-user thresholds** (Nov 12, 2026), including Genie budgets; since Nov 1, 2026 budgets also count **AI Functions** spend (`ai_parse_document`, `ai_extract`, `ai_classify`).
- **PII detection** — built-in detector with categories (PHONE, EMAIL, SSN, etc.); modes: detect, redact, block.
- **Guardrails** — service policies (built-in and custom) controlling how each request and response proceeds based on content and caller identity: prompt-injection, toxicity, block-lists.
- **Fallback routing** — if primary endpoint fails (rate-limited, errored, slow), route to a secondary served entity.
- **Smart routing** (Beta) — automatic model selection for coding-agent **subagents** (since Nov 5, 2026 it routes only subagents: cheaper and faster; paused for Codex). External models supported for subagents (Nov 18, 2026).
- **Payload logging** — request/response written to a Delta payload table; usage/token columns derived.
- **Usage tracking** — token counts and cost rolled up in `system.serving.*` and `system.ai_gateway.usage` (the latter adds coding-agent session metadata + prompt-cache token details).
- **Management API (GA)** — full create/read/update/list/delete for **model services, provider services, and MCP services** across the CLI, SDKs, and **Terraform**. Config also via UI + DABs.
- **Scope extended to agents, MCP, and coding agents**: Unity Catalog registration of AI assets (agents, MCP servers, tools) with GRANT-based access control and runtime governance. **Default OAuth apps for AI agents** (GA) let ChatGPT, Codex, Claude, Claude Code, and Cursor connect to MCP servers without creating an OAuth app.
- **Service policies** — output policies now default to **streaming evaluation** (Beta, Nov 18, 2026); policies can guard **embedding inputs** (Beta). Beyond built-in guardrails: **partner guardrails** (route to a third-party guardrail vendor, block denied calls), **request tags** (require caller-supplied tags before a request proceeds), and **jailbreak screening for MCP tool calls** (screen tool calls/results for jailbreak + prompt injection).
- **Provider credentials** — a provider service's API key can be backed by a **customer-owned UC secret**, so rotation needs no service change; **price multipliers** adjust spend estimates to negotiated rates (external models only).
- **Skills API** (Beta) — Skills REST API with CLI/SDK support in Python, Go, Java, and JavaScript; **publish Skills from a GitHub Action** (Beta, Nov 2026); skills usage (downloads, loads) in audit logs and the dashboard (Beta).
- **Desktop and remote agents** (Nov 2026) — Claude desktop and ChatGPT desktop work agents route through Unity Gateway (subscription relay only in Claude desktop); bring your own ChatGPT subscription to Codex/ChatGPT desktop; Claude Code and Codex work in **SSH tunnel** sessions. `ug configure --global` provisions Claude desktop via **MDM** on macOS; `ug configure --agents copilot` sets up GitHub Copilot in VS Code and Copilot CLI.
- **Insights reports** (Beta, Nov 17, 2026) — agent usage and wasted-token reports, built by Genie Code from unified trace tables.
- **MCP access control** — ABAC **DENY** policies can apply to and attach directly to MCP services (Beta, Nov 2026). Context-based ingress policies can allow ChatGPT and Claude (plus Power BI, Tableau Cloud, dbt Cloud, Genie Slack/Teams apps) as partner platforms.
- **Model catalogue churn** — Nov 2026 additions include Claude Fable 5.2, GPT-6.2 Astra/Sol, Gemini 4 Hydrogen/Carbon/Neon, Kimi K3.1 Pro (+Fast, us-east-1). **GPT-5, GPT-5 mini, and GPT-5 nano retire Dec 11, 2026, and calls are *not* redirected**, so update clients before then.
- **Consumer access (GA)** — consumer-access users query shared services without enabling a preview.
- **Compliance** — supports all compliance standards; on by default for compliance-profile workspaces.
- **Evaluation** — OpenJev (Qwen3.5 4B) usable as an LLM-as-a-judge evaluator (Beta), faster than a full chat evaluator.

## Level 300 — Architecture

```
[Caller] ──► [Gateway-enabled endpoint]
                │
                ▼
        ┌──────────────────────────┐
        │ Gateway request pipeline │
        │ ├ AuthZ check            │
        │ ├ Rate-limit check       │
        │ ├ PII detect/redact      │
        │ ├ Guardrail (input)      │
        │ └ Route to served entity │
        └──────────────────────────┘
                │
                ▼
        [Model: FMAPI / external / custom]
                │
                ▼
        ┌──────────────────────────┐
        │ Gateway response pipeline│
        │ ├ Guardrail (output)     │
        │ ├ PII scrub (optional)   │
        │ ├ Payload log to UC      │
        │ └ Usage emit             │
        └──────────────────────────┘
                │
                ▼
            [Caller]
```

- **All requests flow through Gateway** when enabled, including streaming responses.
- **Fallback routes** are evaluated on error or timeout; multi-hop fallbacks possible (primary → secondary → tertiary).
- **Payload table** is a UC Delta table populated asynchronously to avoid blocking.

## Level 400 — Deep internals

### Rate limits

- Token-based + request-based.
- Scope: per principal (user/SP), per endpoint, per route.
- Backoff with `Retry-After` headers when exceeded.
- Window: sliding (typical) — depends on configuration.

### PII detection

- Built on Databricks' PII classifier; categories tagged in payload-table columns.
- Modes:
  - **Detect** — annotate, don't change.
  - **Redact** — replace with `<PHONE>` etc. in both request (to model) and payload table.
  - **Block** — reject request with explicit error.
- False positives/negatives exist; treat as a defense layer, not a guarantee.

### Guardrails

- Built-in: prompt-injection detection, toxicity, profanity, custom block-lists.
- Custom: regex / SQL UDF on payload columns.
- Applied at input (before model call) and/or output (before returning to caller). Embedding inputs can be guarded too (Beta).

### Fallback routing

- Configured per endpoint: ordered list of served entities.
- Triggers: HTTP 5xx, rate-limit, timeout > threshold.
- Streaming responses: fallback only at session start, not mid-stream.
- Audit logs every fallback event.

### Payload tables

- UC Delta table per Gateway endpoint.
- Schema: request, response, latency, status, identity, token counts, PII categories, fallback applied.
- Sampling configurable; default is full logging (warn: storage growth).

### Usage and cost

- `system.serving.endpoint_usage` (and similar) aggregate per-endpoint token usage; `system.ai_gateway.usage` adds coding-agent session metadata and prompt-cache token details.
- Joinable with `system.billing.usage` for $ per token consumed.
- Cost attribution per principal possible via payload table identity column, and per tag via request/service tags.
- **Usage Dashboard v1.0** surfaces coding-agent adoption, model and user spend, and tag-based attribution. The **Spend Status API** checks usage against one or all budget limits; `ug usage` shows personal and shared spend limits from the CLI.

### Coding-agent and MCP governance

- Terminal coding agents (Claude Code, Codex, Cursor) connect through Unity Gateway; the `ug` CLI handles auth, MCP server wiring, and spend display.
- **Default OAuth apps for AI agents** (GA) remove the per-app OAuth setup for the common agents.
- **MCP services** are first-class governed resources; **jailbreak screening** inspects MCP tool calls and their results for jailbreak / prompt injection before they proceed. **ABAC DENY** policies (Beta) can attach directly to an MCP service.
- Coverage extends beyond the terminal: desktop work agents (Claude desktop, ChatGPT desktop), SSH-tunnelled sessions, and GitHub Copilot, with MDM-based fleet provisioning via `ug configure --global`.
- **Genie One MCP / Genie Ontology** — external agents (ChatGPT, Claude, Copilot) reach the ontology through Gateway-governed MCP, under the caller's UC permissions.
- **Service policies** can require caller-supplied **request tags** and can route traffic to **partner guardrail** vendors, blocking denied calls.
- Coding-agent activity (tools, skills) appears alongside model requests in unified traces.

### External model semantics

- Gateway holds credentials for external providers (in UC).
- Requests transparently re-shape provider-specific schemas (OpenAI, Anthropic) into a unified format if the served entity defines such mapping.
- Egress through Gateway means an extra hop; latency cost is small but non-zero.

### Streaming behaviour

- Server-Sent Events supported; Gateway pipelines work on the request and at-end-of-stream for token counting + final guardrail check.
- Output policies now **default to streaming evaluation** (Beta, Nov 2026): they assess the stream as it's produced rather than only at the end. This narrows the old mid-stream blind spot, but validate block/latency behaviour for your policy before relying on it; for hard requirements, still scan post-hoc.

### Multi-endpoint / shared Gateway

- A workspace can configure Gateway policies that apply across endpoints (org-wide defaults), with per-endpoint overrides.
- Useful for "no PII leaving the platform" policies enforced uniformly.

### Limits / realities

- Rate-limit enforcement isn't strict-real-time — small over-shoot possible under burst.
- PII detection has false-positive cost (over-redaction) and false-negative risk (real leak).
- Payload table size: scale carefully; sample for high-volume endpoints.
- Adding Gateway to an existing endpoint can change response latency profile slightly.
- External providers' own rate limits still apply *under* Gateway; Gateway can't conjure capacity.

### Smart routing

- Unity Gateway can automatically route coding-agent **subagent** calls to a cheaper or more efficient model without the caller specifying (top-level agent turns stay on the chosen model since Nov 2026). Paused for Codex; external models supported for subagents.
- Optimises spend while maintaining quality targets; configurable per endpoint.
- Selection logic is Databricks-managed; not a general arbitrary routing DSL.

### Mental model

Unity Gateway is **"a smart proxy for model endpoints, agents, MCP tools, and coding agents"**. Same role Apigee/Cloudflare play for web APIs — auth, throttling, observability, content policies — but tuned for LLM specifics (tokens, PII, prompt injection, jailbreak) and extended to the full agentic runtime, including terminal coding agents and their spend.

---

## Anti-patterns — where you should not use Unity Gateway

- **Trivial single-internal-model deployments.** If you serve one model, internally, with no compliance requirements, the overhead may not pay back.
- **Trust PII detection as the only line of defense.** It catches a lot; it doesn't catch everything.
- **Use Gateway as a custom LLM router for very complex routing logic.** Built-in fallback works; arbitrary "if-then-else" routing isn't first-class.
- **Hard real-time mid-stream moderation guarantees.** Streaming evaluation (Beta) helps, but for compliance-grade guarantees scan transcripts post-hoc.
- **As a substitute for external provider's own quotas.** Provider limits sit underneath Gateway.
- **For inter-service / microservice routing (non-LLM).** Use a normal API gateway / service mesh.
- **High-throughput edge inference.** Each request pays the proxy hop.
- **Without payload table cost planning.** Volume can blow storage budgets fast.
- **Multi-org collaboration.** Use Clean Rooms; Gateway is for in-workspace policy.
- **As a one-stop "agent framework".** Gateway governs endpoints; agent orchestration is separate (Agent Bricks / LangGraph).

## Weaknesses — areas Unity Gateway does not do well

- **PII false positives/negatives.** No model is perfect; tune carefully.
- **Guardrail customisation is improving but uneven.** Built-ins are good; you can now add request-tag requirements and route to partner guardrail vendors, but fully bespoke rules are still basic SQL/regex.
- **Streaming guardrails still maturing.** Streaming evaluation is now the default for output policies, but it's Beta; mid-stream failover and blocking semantics need testing.
- **Per-endpoint or org-wide; less middle ground.** Policy hierarchies aren't very rich.
- **Rate-limit enforcement isn't strict-realtime.** Burst over-shoot possible.
- **Observability is improving but still table-first.** Usage Dashboard and Insights reports (Beta) cover common views; anything bespoke means SQL on UC tables.
- **Cost attribution requires SQL.** No first-class "cost per user this week".
- **External provider header pass-through can be lossy.** Some provider-specific options don't traverse.
- **Latency overhead for very small calls.** Tens of ms can matter for high-volume cheap calls.
- **Failover-on-error has limits.** Mid-call failures during streaming are hard.
- **Multi-region setup limited.** Gateway lives per workspace/region.
- **Policy testing tooling is basic.** Hard to safely test new guardrails without affecting live.
- **Model churn is fast and not always redirected.** Retirements (e.g., GPT-5 family on Dec 11, 2026) can break hard-coded model names. Pin via a model service and alias, not raw model IDs.

---

## Sources

- [Unity Gateway docs](https://docs.databricks.com/en/ai-gateway/) — as of December 3, 2026 (formerly Mosaic AI Gateway)
- [Release notes — November 2026](https://docs.databricks.com/aws/en/release-notes/product/2026/november) · [October 2026](https://docs.databricks.com/aws/en/release-notes/product/2026/october)
- [Genie Ontology (this doc set)](../GenieOntology/genie-ontology.md)
- [Rate limits](https://docs.databricks.com/aws/en/ai-gateway/rate-limits)
- [PII detection](https://docs.databricks.com/aws/en/ai-gateway/pii-detection)
- [Fallback routing](https://docs.databricks.com/aws/en/ai-gateway/fallback)
- [Usage tracking](https://docs.databricks.com/aws/en/ai-gateway/usage)
- [Unity Gateway API, CLI & SDKs](https://docs.databricks.com/aws/en/ai-gateway/)
- [Coding agents on Unity Gateway (`ug` CLI)](https://docs.databricks.com/aws/en/ai-gateway/)
- [Glossary](../Glossary/glossary.md)
