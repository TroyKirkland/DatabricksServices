# Genie Ontology

> **Status (as of 2026-12-03):** Genie Ontology **GA** (Nov 9, 2026). Pages **GA** (Nov 2026; launched Beta). Domains / Discover page **GA** (Oct 8, 2026); Domains REST API **Beta**. Genie Search **GA**; SharePoint indexing **Beta**. External knowledge sources (Power BI) **Beta**. Ontology Manager **Beta, coming soon**. Curating ontology snippets currently has **no customer cost** (Databricks may change this with notice).

## Level 100 — What it is

Genie Ontology is Databricks' **shared business-context layer for agents**. It answers the question every NL-to-SQL and coding agent gets wrong out of the box: *"what does the business mean by 'active customer', 'net revenue', or 'churn' — and which table/agent is the right place to look?"* It combines two kinds of knowledge:

- **Learned knowledge** — **ontology snippets** (metric definitions, business rules, authoritative-source hints) that agents extract automatically from what your people already built: metric views, dashboards, SQL queries (including dbt and other tools running on Databricks), notebooks, Genie Agents, and BI semantic models.
- **Modeled knowledge** — what stewards define explicitly in **Unity Catalog semantics**: [[glossary:Metric View]]s (how to calculate), [[glossary:Domain]]s (where to look), [[glossary:Page]]s (what a concept means), certification/deprecation, and curated [[glossary:Genie Agent]]s.

Three takeaways:

- **One context layer, many consumers.** Genie One, Genie Agents, Genie Code, and external agents (ChatGPT, Claude, Microsoft Copilot via the [[glossary:Genie One MCP server]]) all read the same ontology.
- **Mostly learned, partly governed.** Agents do the bulk of the work by mining existing assets; humans govern the small set of definitions that must be exact.
- **Permission-aware by construction.** A user only sees snippets derived from assets they can already access in Unity Catalog.

> Shorthand: **Metric views = how to calculate · Pages = what a concept means · Domains = where to look · Genie Ontology = the learned context that connects them.**

## Level 200 — The product surface

| Object | What it is | Authored by | Status |
|---|---|---|---|
| **Ontology snippet** | Auto-extracted, reusable piece of business context: a metric definition, a business rule, or an authoritative-source hint ("for pipeline questions use the *Sales Pipeline* Genie Agent"). | Agents (automatic) | GA |
| **Metric view** | Certified KPI definition in UC (measures, dimensions, window measures, relationships). | Data/analytics engineers | GA (relationships Beta) |
| **Domain / subdomain** | Account-level grouping of assets and Pages by business area, backed by a governed tag. Up to 5 levels (`Finance/Tax`). Default `system.general_domain` ("General"). | Curators | GA (REST API Beta; Terraform `databricks_domain`) |
| **Page** | Authoritative, owned definition of a business term, entity, or acronym. Fields: domain (required), owner, synonyms, description, rich-text body with `@` asset references, related assets, sources. | Consumers draft; Page managers/curators publish | GA |
| **Certification / deprecation** | `system.certification_status` system tag (Certified / Deprecated) on tables, metric views, Pages, etc. | Curators | GA |
| **Curated Genie Agent** | A Genie Agent treated as an authoritative source for its topic. | Genie Agent owners | GA |
| **Genie Search** | Indexes Google Drive, Jira, Confluence, Workday (SharePoint Online Beta) with source ACLs enforced. **Genie One only** — Genie Code does not use it. | Account admins connect sources | GA |
| **External knowledge sources** | Pulls BI semantic models (measures, calculated columns, relationships) in and converts them to snippets. Power BI today; Tableau and Sigma announced. | Account admin enables the "External knowledge" preview | Beta |
| **Organizational directory** | People, teams, reporting lines from Workday; feeds Genie One's org directory and the ranking signal. | Account admins | GA |
| **Ontology Manager** | Steward UI: coverage assessment, promote snippets → Pages, interactive graph. | Stewards | Beta (coming soon) |

**Authoring paths**

- **UI** — Discover page → Domains → Pages. Drafts are hidden by default ("Show drafts").
- **Genie Code** — drafts a Page from attached material; the **"Bulk import Pages"** conversation starter extracts one atomic Page per concept from UC/workspace assets, files, public links, and MCP-connected tools (Confluence, Slack, Google Docs, GitHub). Everything lands as a draft.
- **REST** — Pages API (`/api/knowledge/v1/page`: create/read/update/delete/list; listing needs `MANAGE DISCOVER` or `MANAGE DOMAIN`). Domains API (Beta). Terraform `databricks_domain`. No SQL DDL for Pages or Domains.
- **Inspecting snippets** — under any Genie response, click **Genie Ontology** to see each snippet's description, source asset, author, domains, and lineage. Snippets also show in Genie's thinking steps and citations.

## Level 300 — Architecture

```
          ┌──────────────── Sources of learned knowledge ─────────────────┐
          │ metric views · dashboards · SQL query history (incl. dbt)     │
          │ notebooks · Genie Agents · Power BI semantic models (Beta)    │
          └───────────────────────────────┬───────────────────────────────┘
                                          │ agentic extraction, refreshed as sources change
                                          ▼
   ┌──────────────────────── GENIE ONTOLOGY ──────────────────────────────┐
   │  Learned:  ontology snippets (metric defs · business rules ·         │
   │            authoritative-source hints) — each inherits source ACLs   │
   │  Modeled:  UC semantics — Metric Views · Domains/subdomains · Pages  │
   │            · certification/deprecation · curated Genie Agents        │
   │  Signals:  org directory (Workday) · usage · freshness · authorship  │
   │                                                                      │
   │  OntoRank: relevance + authority ranking, conflict resolution,       │
   │            filtered to what *this* user can access                   │
   └───────────────┬───────────────────────┬──────────────────────────────┘
                   │                       │
     ┌─────────────▼─────┐   ┌─────────────▼────────┐   ┌──────────────────────────┐
     │ Genie One /       │   │ Genie Code           │   │ Genie One MCP server     │
     │ Genie Agents      │   │ (no Genie Search)    │   │ → ChatGPT, Claude,       │
     │ (+ Genie Search)  │   │                      │   │   Copilot, Cursor …      │
     └───────────────────┘   └──────────────────────┘   └────────────┬─────────────┘
                                                                     │
                                     Unity Gateway: agent connections, budgets,
                                     guardrails, audit · Unity Catalog: permissions,
                                     lineage, definitions
```

**Governance split**

- **Unity Catalog** owns permissions, lineage, definitions, and certification.
- **[[glossary:Unity Gateway]]** owns *how agents reach the ontology*: MCP connections, budgets, usage limits, guardrails, and audit.
- **Domain delegation** — curation scales by granting `MANAGE DOMAIN` to business-area owners instead of centralising everything on a platform team.

**Privilege model (Discover / Domains / Pages)**

| Privilege | Scope | Grants |
|---|---|---|
| `MANAGE DISCOVER` | Account | Curator over every domain, subdomain, and Page. Account & workspace admins hold it by default. |
| `MANAGE DOMAIN` | Domain/subdomain (and below) | Curator for that subtree: create subdomains, publish, certify/deprecate, grant `MANAGE PAGES`. |
| `MANAGE PAGES` | Account / domain / subdomain | Page manager: edit, publish/unpublish, delete, change owners, resolve suggestions. **Granted to All account users on every domain by default** — revoke it to restrict publishing. |
| `BROWSE` / `VIEW` | Asset | Required for consumers to see items in a domain section. |

Pages themselves carry no grants — they inherit from their domain/subdomain.

**Key trade-offs**

- **Breadth vs. precision.** Learned snippets give wide coverage for free; Pages and certified metric views give precision but cost steward time. The design assumes you only hand-curate the high-impact, ambiguous terms.
- **Permission-aware vs. consistent.** Two users can get different context (and therefore different answers) because they can see different source assets.
- **Account-wide vs. workspace-scoped.** Domains and Pages are account-level and replicated globally; that's good for consistency, bad if you wanted per-workspace semantics or strict data residency for definitions.

## Level 400 — Deep internals

### Snippet lifecycle

- **Extraction** — agents read the source assets listed above and emit typed snippets (metric definition / authoritative source / business rule). Query history is a source, so SQL from external tools (dbt, BI extracts) that *runs on Databricks* contributes even if the tool isn't integrated.
- **Refresh** — snippets are maintained as their sources change. The cadence is not documented, so don't promise "real-time" re-learning.
- **Immutability** — learned snippets **cannot be edited**. To fix one, fix the source asset, deprecate it, or override the concept with modeled knowledge (a Page or certified metric view).
- **Permissions** — each snippet inherits the ACL of its source asset. **Exception:** snippets from *external knowledge sources* (BI semantic models) are visible to **all users in the account**. Treat Power BI measure names and descriptions as account-public.

### OntoRank — ranking and conflict resolution

- Each snippet carries an **authority score** from source origin, usage frequency, and freshness.
- At question time Genie ranks the relevant snippets, then resolves conflicts using **certification, popularity, and author signals**. The org directory adds proximity: knowledge from close collaborators and subject-matter experts weighs more.
- Precedence in practice: **Pages > certified assets / metric views / curated Genie Agents > popular learned snippets > long-tail snippets.** Genie One explicitly prioritises a Page over learned knowledge.
- When conflicts can't be resolved, Genie may **ask a clarifying question** rather than guess.
- Weights are not exposed or tunable. Your levers are *what* you certify, *what* you deprecate, and *which* concepts you pin with Pages.

### Pages internals

- Belongs to exactly one domain/subdomain; requires at least one domain to exist first.
- **Draft → published** lifecycle. Drafts are used only in the **owner's** Genie One conversations; published Pages are used in all conversations. You can test a definition privately before rolling it out.
- **Suggestions** are batched per save. Accepting one batch **clears all other pending batches**, and that can't be undone. Coordinate edits on contentious terms.
- **Certification** uses the same `system.certification_status` system tag as tables, so "certified" means one thing across the estate.
- **Audit** — `system.access.audit`, service name `pages` (account-level): create/update/delete/view/asset-linking.

### Domains internals

- Domain = governed tag. Subdomain tag = `{parent}/{child}` (e.g., `Finance/Tax`). Each level has its **own** tag: tagging an asset `Finance/Tax` does **not** tag it `Finance`, but it does appear in the direct parent's view (one level up only).
- Catalog/schema tags propagate to their children, and an inherited tag can't be removed from a child. Tag at the right level.
- Renames change only the display name, not the tag, so assets stay attached.
- Combined domain + subdomain count per account is capped (see resource limits); `system.general_domain` doesn't count.
- Subdomains are managed only from the **workspace-level** Manage Discover page in this release.

### Hard limits & constraints

- **No CMK** for ontology snippets or Pages (Databricks-managed keys only).
- **Global replication** of Page and domain metadata. Don't put PII or regulated data in names, synonyms, descriptions, or bodies.
- **Compliance security profile:** Pages are supported only for HIPAA, PCI-DSS, C5, TISAX, HITRUST. The Discover page is disabled by default on CSP workspaces, so an admin must enable it.
- **Not available** in AWS GovCloud / GovCloud DoD.
- **Genie Search** feeds Genie One only, not Genie Code.

### Benchmark claim (vendor-run, treat accordingly)

Databricks' GA post reports a 91% pass rate for Genie with the ontology vs. 58% / 45% for two unnamed agents, at roughly a third of the wall time and half the tokens. It was run on a synthetic UK energy-supplier workspace, five runs per task. It's useful as a direction of travel. Ask the account team to run it in *your* workspace before quoting numbers.

### Mental model

Think of Genie Ontology as **a knowledge graph that builds itself from your query exhaust, governed by Unity Catalog**. The learned layer is the "wiki nobody had to write"; Pages and certified metric views are the "constitution" that overrides it. Your job as a steward isn't to model the business top-down. It's to **find where the learned layer is wrong or ambiguous and pin those concepts.**

---

## Anti-patterns — where you should not use it

- **Treating learned snippets as a certified semantic layer.** For finance-grade KPIs, define [[glossary:Metric View]]s and certify them; snippets are discovery, not contract.
- **Replacing a dedicated data catalog/glossary workflow (Collibra, Alation) wholesale on day one.** Use the Pages REST API to sync authoritative terms in; migrate deliberately.
- **Putting sensitive data in Pages.** Metadata is replicated globally and not CMK-protected. Keep PII and regulated content in UC tables behind masks.
- **Expecting per-workspace semantics.** Domains/Pages are account-level. If two business units truly disagree on a term, model them as separate subdomains with separate Pages, not separate workspaces.
- **Using it as an access-control mechanism.** Domains organise; UC grants, row filters, and ABAC secure. Don't rely on "it's not in the domain" to hide data.
- **Hand-curating everything top-down.** Writing hundreds of Pages up front wastes steward time; let the learned layer run, then pin the 20–50 contested terms.
- **GovCloud or non-supported compliance profiles.** Not available there; use metric views + Genie Agent instructions instead.
- **Feeding Genie Code with Genie Search content.** Not supported. For code-context, connect MCP sources to Genie Code directly.
- **Assuming Power BI semantics stay private to a team.** External-knowledge snippets are account-visible; don't connect models with confidential measure logic.
- **As a general-purpose enterprise knowledge graph / RDF store.** No SPARQL, no OWL reasoning, no custom edge types. For graph analytics use a graph DB or GraphFrames on Delta.

## Weaknesses — areas it does not do well

- **Opaque ranking.** OntoRank weights aren't visible or tunable. Indirect levers only (certify, deprecate, Pages).
- **Learned snippets aren't editable.** Fixing a wrong one means fixing the source or overriding it, which is slow when the source is someone else's dashboard.
- **Undocumented refresh cadence.** You can't guarantee a newly corrected query is reflected by a given time.
- **Per-user context variability.** Permission-gated snippets mean different users get different context. This is correct, but hard to debug.
- **External knowledge is account-wide and Power BI-only** (Beta). Tableau/Sigma and lineage aren't there yet.
- **No CMK, global metadata replication.** Blocks some regulated customers outright.
- **Subdomain management is workspace-UI only**; no account-console path yet, and the Domains API is still Beta.
- **Suggestion workflow is blunt.** Accepting one batch wipes others; there's no merge.
- **Steward tooling is immature.** Ontology Manager (coverage, promotion, graph) is still "coming soon".
- **Default `MANAGE PAGES` for all users.** Wide-open publishing out of the box; most enterprises will want to revoke and delegate.
- **Benchmark evidence is vendor-only.** No independent evaluation yet.
- **Pricing is free "currently"**, with explicit notice that it may change. Budget for it becoming metered.

---

## Sources

- [Announcing GA of Genie Ontology (Databricks blog)](https://www.databricks.com/blog/announcing-ga-genie-ontology)
- [Unity Catalog Pages: a governed home for your business knowledge (Databricks blog)](https://www.databricks.com/blog/unity-catalog-pages-governed-home-your-business-knowledge-genie-ontology)
- [Genie Ontology docs](https://docs.databricks.com/aws/en/genie/genie-ontology)
- [Pages docs](https://docs.databricks.com/aws/en/uc-semantics/pages)
- [Domains and subdomains docs](https://docs.databricks.com/aws/en/uc-semantics/domains)
- [Starter journey: domains, subdomains, and Pages](https://docs.databricks.com/aws/en/getting-started/starter-journey/genie-ontology/domains-subdomains-pages)
- [Release notes — November 2026](https://docs.databricks.com/aws/en/release-notes/product/2026/november) · [October 2026](https://docs.databricks.com/aws/en/release-notes/product/2026/october)
- [Glossary](../Glossary/glossary.md)
