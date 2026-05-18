# Lakehouse Federation

## Level 100 — What it is

Lakehouse Federation lets you query **other databases as if they were UC tables** — without copying the data. A "foreign catalog" in UC proxies queries to an external system (Snowflake, Postgres, SQL Server, BigQuery, Redshift, MySQL, Salesforce Data Cloud, and others) with credential management, governance, and best-effort query pushdown.

- **No copy**: queries hit the source live.
- **UC-governed**: foreign catalogs respect UC permissions and lineage.
- **SQL-anywhere**: write Spark SQL / DBSQL queries that span lakehouse + external sources.

## Level 200 — The product surface

- **Connection** — a UC securable storing the connection type (e.g., `SNOWFLAKE`), host, credentials. Credentials managed in UC.
- **Foreign catalog** — a UC catalog backed by a connection; mirrors the external system's schemas/tables read-only (or with limited write for some sources).
- **Supported sources** (as of 2026, varies): PostgreSQL, MySQL, SQL Server, Azure Synapse, Snowflake, Redshift, BigQuery, Salesforce Data Cloud, Salesforce, MongoDB (preview), Oracle (preview).
- **Query pushdown** — Spark pushes filters, projections, aggregates to the source when possible.
- **Authoring** — Catalog Explorer UI, SQL `CREATE CONNECTION`, REST API, Terraform, or Databricks Asset Bundles.

## Level 300 — Architecture

```
[Spark / DBSQL query] ──► [UC Foreign Catalog resolution] ──► [JDBC / native connector]
                                                                       │
                                                                       ▼
                                                          [External database executes]
                                                                       │
                                                                       ▼
                                                          Result rows ──► back to Spark
```

- **UC** owns the connection and credential; query authors don't see source credentials.
- **Spark catalyst** asks the source what it can push down (predicates, aggregates, joins on a single source). What can't be pushed gets executed in Spark after pulling rows.
- **Photon** handles the post-pull execution efficiently; large pulls are still bottlenecked by network + source.
- **Permissions**: GRANT SELECT on the foreign catalog applies; UC tracks lineage and audit. Source-side permissions of the connection's identity also apply.

## Level 400 — Deep internals

### Pushdown — what works, what doesn't

- **Always push**: simple predicates (`WHERE col = ?`), projections, `LIMIT`, single-table aggregations on common functions.
- **Often push**: joins between two tables in the *same* source, common window functions.
- **Rarely push**: UDFs (Spark-only), Photon-only functions, cross-source joins (impossible — different sources, no shared engine).
- The `EXPLAIN` output shows what was pushed (e.g., `*Scan JDBCRelation` includes a pushed predicate list).
- Failure to push doesn't fail the query — it pulls rows and processes in Spark. This is the silent perf killer.

### Cross-source joins

- A query joining a foreign Snowflake table with a Delta table runs **two separate scans** (Snowflake reads + Delta reads) and joins inside Spark/Photon.
- This is the right design (Snowflake and Delta can't share a plan), but it pulls bytes over the wire. Filter aggressively before joining.

### Credential management

- The connection stores credentials in UC, encrypted with the metastore's key.
- Source-side identity is the *connection's* identity, not the query author's. This means UC enforces who can use the connection (`USE CONNECTION`), but the source-side audit shows one user.
- For per-user identity, look at workspace-specific options (e.g., Snowflake OAuth identity federation, where each user authenticates separately).

### Query lifecycle

- Parse, resolve foreign catalog references against UC's foreign-catalog metadata cache.
- Plan with pushdown rules per source type.
- Execute: source-side query runs; rows stream back; Spark continues the plan.
- Result rows accrue Spark / Photon execution cost on the warehouse side and read cost on the source side.

### Per-source quirks

- **Snowflake**: warehouse cost on the Snowflake side accrues per query. Pushdown is good but not all Snowflake-specific functions are mapped.
- **PostgreSQL / MySQL**: solid pushdown. For high-volume / high-latency, prefer Lakeflow Connect CDC + Delta over federation.
- **SQL Server**: similar to Postgres; double-check date/timestamp handling.
- **BigQuery**: pushdown via BQ JDBC; large pulls expensive due to BQ slot model.
- **Redshift**: data unloaded via temporary S3 area in some implementations.
- **Salesforce Data Cloud**: query via SQL surface; rate-limit-aware.

### Caching

- No first-class result cache for federated queries by default.
- DBSQL warehouse result cache may apply to identical federated queries.
- For repeat workloads, materialise into a Delta table (via INSERT OVERWRITE / MERGE / streaming) instead of re-federating.

### Limits / realities

- Foreign catalog refresh on schema changes is not always automatic; you may need to refresh the catalog manually.
- Foreign tables are read-only for most sources; writes via federation are limited.
- Per-query cost has two components: warehouse DBU + source-side cost. Cost attribution is messy.
- Some source-specific types don't map cleanly to Spark types; expect string coercion in edge cases.
- Network egress: cross-region federation will hurt; co-locate when possible.

### Mental model

Federation is **"a JDBC connection pool with UC governance and pushdown intelligence"**. Best for: exploratory queries across heterogeneous sources, governed access to external systems, building proofs-of-concept without copying. Worst for: hot production paths where copy-then-query would be cheaper and faster.

---

## Anti-patterns — where you should not use Lakehouse Federation

- **Production batch ETL.** Repeat federated queries cost both sides; mirror via Lakeflow Connect instead.
- **Hot dashboards.** A dashboard hitting Snowflake via federation 100×/day pays Snowflake compute 100×. Mirror first.
- **Sub-second OLTP lookups.** Federation latency floor is the source DB's latency floor plus pushdown overhead.
- **High-fan-out joins across many sources.** Each source scanned separately; pulls bytes; falls apart fast.
- **Write-heavy operations.** Most federations are read-only.
- **Workloads sensitive to source-side compute cost.** Federation makes Databricks queries cost on the source.
- **Sources behind unreliable networks.** Network-flakiness becomes your problem.
- **Real-time streams.** Federation is query-on-demand, not streaming.
- **As a permanent data architecture.** Use it to discover/scope/build; mirror or replicate for steady state.
- **Cross-region without willingness to pay egress.** Hidden cost.

## Weaknesses — areas Lakehouse Federation does not do well

- **Pushdown coverage is uneven.** What pushes vs not is per-source and per-operator; surprises happen.
- **Per-user source identity is hard.** Connection identity is the default; per-user requires OAuth federation per source.
- **No automatic schema refresh.** Source schema changes require manual catalog refresh.
- **Limited writes.** Read-only on most sources.
- **Result caching weak.** Federation results aren't natively cached for reuse.
- **Lineage stops at the foreign edge.** UC sees "queried foreign table"; doesn't see source-side lineage.
- **Type fidelity issues.** Vendor-specific types (Snowflake VARIANT, BQ STRUCT) need coercion.
- **Cost attribution split.** Databricks side known via system tables; source side via the vendor's billing system.
- **Source-side audit shows one user.** Connection identity, not query author.
- **Throughput governed by source.** A slow Postgres is a slow federated query.
- **Some sources need extra setup.** SSL certs, custom ports, host allow-lists.
- **No first-class join-pushdown across sources.** By design.

---

## Sources

- [Lakehouse Federation docs](https://docs.databricks.com/aws/en/query-federation/)
- [Supported data sources](https://docs.databricks.com/aws/en/query-federation/#supported-sources)
- [CREATE CONNECTION reference](https://docs.databricks.com/aws/en/sql/language-manual/sql-ref-syntax-ddl-create-connection)
- [Query pushdown internals](https://docs.databricks.com/aws/en/query-federation/configure-pushdown)
- [Glossary](../Glossary/glossary.md)
