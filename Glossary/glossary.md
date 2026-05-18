# Databricks Glossary

Shared term reference for the per-product docs in `../`. Add new entries here whenever a product doc introduces a load-bearing term.

> Convention: product docs cite terms as `[[glossary:term]]`. Terms are alphabetised within each category. Italicised cross-references link to other glossary entries.

---

## Compute & runtime

- **Classic compute** — Spark clusters that you size and that run inside your cloud account's VPC/VNet. Slower to start, longer to keep warm, can use init scripts and custom libraries. Required for *ingestion gateways* and some legacy workloads.
- **Cluster** — A driver + worker VM group running Spark. Multi-node, single-node, or pool-backed. Has a *Databricks Runtime* version.
- **Databricks Connect** — Client library that lets a local IDE/Python process talk to a remote Databricks cluster via *Spark Connect*. Replaces the legacy "DB Connect v1" RPC.
- **Databricks Runtime (DBR)** — Versioned bundle of Spark + Photon + ML libraries + cloud SDKs. Long-Term Support (LTS) releases supported ~2 years. ML and GPU variants pre-install additional libraries/drivers.
- **DBU (Databricks Unit)** — Unit of consumption Databricks bills in. Different SKUs (Jobs, All-Purpose, SQL, DLT/LDP, Serverless) have different DBU rates.
- **Photon** — Databricks' C++ vectorized execution engine. Engages automatically for supported SQL/DataFrame operators; falls back to JVM Spark when unsupported.
- **Pool** — Pre-warmed VMs that clusters can draw from to skip cold-start latency.
- **Serverless compute** — Databricks-managed compute that runs in Databricks' account, not yours. Scale-to-zero, fast startup, no VPC. Available for SQL Warehouses, Jobs, Notebooks, LDP, and Model Serving.
- **Spark Connect** — Open-source client/server protocol that decouples Spark client code from the JVM driver. Underpins *Databricks Connect*.
- **SQL Warehouse** — A SQL-only compute endpoint. Three flavors: **Serverless** (fastest, managed by Databricks), **Pro** (in your VPC, supports advanced governance), **Classic** (legacy in-your-VPC).

## Storage, format, governance

- **ACID** — Atomic-Consistent-Isolated-Durable transactions. Delta provides ACID at the table level via the *transaction log*.
- **CDF (Change Data Feed)** — Delta feature that exposes per-row change events (`_change_type` insert/update/delete) for downstream consumers.
- **Column mapping** — Delta feature decoupling logical column names from physical Parquet field IDs. Required for renames and `_change_type` on some operations.
- **Delta Lake** — Open transactional storage format on top of Parquet, with a JSON+checkpoint transaction log in `_delta_log/`.
- **Delta Sharing** — Open protocol for sharing Delta tables across orgs without copy. D2D = Databricks-to-Databricks (richer); D2O = Databricks-to-Open-source (basic).
- **Delta UniForm** — A Delta table that simultaneously exposes Iceberg and/or Hudi metadata so non-Databricks readers can consume it as those formats.
- **Deletion vector** — Soft-delete metadata that marks Parquet rows as deleted without rewriting the file. Speeds MERGE/DELETE/UPDATE.
- **External location** — UC object pointing at a cloud-storage prefix with a *storage credential*. Where external tables / volumes live.
- **External table** — UC table whose data lives outside the metastore-managed root.
- **Hive Metastore (HMS)** — Legacy per-workspace metastore. Pre-UC. Avoid for new work.
- **Liquid clustering** — Delta layout strategy that auto-clusters data on declared columns; supersedes `PARTITIONED BY` and `ZORDER` for most cases.
- **Managed table** — UC table whose data is stored in the metastore's managed root. UC owns the files' lifecycle.
- **Metastore** — UC's top-level catalog container, one per region per account. Holds catalogs → schemas → tables/views/volumes/models/functions.
- **OPTIMIZE** — Delta command that compacts small files. With `ZORDER BY` or liquid clustering, also reorganises layout.
- **Predictive optimization** — UC feature that automatically runs OPTIMIZE/VACUUM on managed tables when worthwhile.
- **Row filter / column mask** — UC functions applied at query time to filter rows or mask cells based on the caller's identity/attributes.
- **Schema** (UC sense) — Mid-tier namespace inside a catalog. `<catalog>.<schema>.<table>`. (Spark also uses "schema" for table structure — context disambiguates.)
- **Storage credential** — UC object wrapping an IAM role / managed identity used to access cloud storage.
- **System tables** — UC catalog `system.*` exposing billing usage, audit, lineage, query history, etc.
- **Time travel** — Querying a Delta table at a prior version (`VERSION AS OF`) or timestamp (`TIMESTAMP AS OF`). Bounded by VACUUM retention.
- **Unity Catalog (UC)** — Databricks' unified governance plane: tables, models, volumes, ML features, lineage, audit, ABAC, fine-grained access control.
- **UC Volume** — A governed non-tabular storage abstraction. Path scheme `/Volumes/<catalog>/<schema>/<volume>/...`. Managed or external.
- **VACUUM** — Delta command that physically removes files no longer in the latest version after a retention window (default 7 days).
- **Z-order** — Multi-dimensional Delta data-skipping ordering. Largely superseded by liquid clustering.

## Streaming & change capture

- **APPLY CHANGES INTO** — LDP statement that applies a CDC change feed to a streaming table, handling inserts/updates/deletes with optional SCD Type 1 or 2.
- **Auto Loader** — `cloudFiles` Structured Streaming source for incremental file ingestion. Two discovery modes: directory listing and file-notification (event-driven).
- **Change Tracking** (SQL Server) — Lightweight SQL Server feature that records *which rows* changed (no values, no operation type). Lower source overhead than CDC.
- **CDC (Change Data Capture)** — A capture mechanism (DB-specific) that emits insert/update/delete events with column-level history. Heavier than Change Tracking.
- **Idempotent write** — A write that produces the same final state regardless of how many times it's applied. `APPLY CHANGES INTO` is idempotent on its sequence key.
- **LSN (Log Sequence Number)** — Monotonic position in a source database's transaction log (or equivalent: GTID for MySQL, SCN for Oracle, WAL LSN for Postgres). Used by CDC consumers as their checkpoint.
- **Materialized view (MV)** — A streaming/batch-refreshed table whose contents are a query result. In LDP and DBSQL.
- **SCD Type 1 / Type 2** — Slowly-changing-dimension patterns. Type 1 keeps current state; Type 2 keeps a row per historical state with `__START_AT`/`__END_AT`.
- **Streaming table (ST)** — A Delta table written incrementally by a streaming source, declared in LDP or DBSQL.
- **Structured Streaming** — Spark's micro-batch/continuous streaming framework. Underpins Auto Loader, LDP streaming tables, and most Databricks streaming.
- **Zerobus** — Databricks' gRPC ingest SDK that writes directly to Delta tables without a Kafka/Kinesis hop.

## Orchestration & deployment

- **Asset Bundle (DAB)** — YAML-defined bundle of jobs/pipelines/dashboards/apps that can be deployed via `databricks bundle deploy`. CI/CD primitive.
- **Job** (Lakeflow Job) — Orchestration unit composed of tasks with dependencies, triggers, retries, and notifications.
- **Notebook** — Mixed-language interactive document (Python/SQL/Scala/R) stored in workspace or Git.
- **Repos / Git folder** — Workspace folder synced to a Git remote.
- **Service principal** — Non-human identity for automation; supports OAuth, PAT, or federated auth.
- **Task** — One step inside a Job; can be a notebook, Python wheel, JAR, SQL query, dbt, LDP pipeline trigger, or for-each.
- **TaskValues** — Small key-value payload one task can publish for downstream tasks to read.
- **Trigger** — How a Job starts: scheduled (cron), continuous, file arrival, or table update.

## SQL & analytics

- **AI/BI Dashboards** — Successor to Lakeview; native dashboarding inside Databricks. Datasets + widgets + parameters.
- **AI/BI Genie** — NL-to-SQL conversational interface scoped to a Genie Space.
- **DBSQL** — Databricks SQL: warehouses, queries, dashboards, alerts.
- **Genie Space** — A bounded set of tables + curated instructions + example SQL that an LLM uses to answer questions.
- **Lakehouse Federation** — UC foreign catalogs that proxy queries to Snowflake, Postgres, SQL Server, BigQuery, Redshift, MySQL, etc.
- **Lakeview** — Legacy name for AI/BI Dashboards.
- **Materialized view** *(see also Streaming section)* — In DBSQL, an MV refreshed by a serverless pipeline behind the scenes.
- **Pipe syntax (`|>`)** — DBSQL operator-chained SQL alternative to nested subqueries.
- **Statement Execution API** — REST API to submit SQL to a warehouse without JDBC/ODBC.

## AI / ML

- **Agent Bricks** — Eval-driven builder for production agents: Knowledge Assistant, Genie Space, Multi-Agent Supervisor.
- **ChatAgent / ResponsesAgent** — MLflow agent interfaces for serving conversational/agentic models with tracing.
- **External model** — Model Serving endpoint that proxies to an outside provider (OpenAI, Anthropic, Cohere, Bedrock). Subject to Mosaic AI Gateway policies.
- **Feature Store / Feature Engineering in UC** — Feature tables in UC + optional online tables; supports point-in-time joins for training-serving parity.
- **Foundation Model APIs (FMAPI)** — Databricks-hosted foundation models. Pay-per-token for some, Provisioned Throughput for production.
- **MLflow** — Open-source experiment tracking + model registry + tracing + evaluation. On Databricks, registered models live in UC.
- **Model Serving endpoint** — Hosted inference endpoint for an MLflow model or external model. Serverless, scale-to-zero, GPU-optional.
- **Mosaic AI** — Umbrella brand covering Model Serving, Vector Search, Gateway, Agent Bricks, Foundation Model APIs.
- **Mosaic AI Gateway** — Policy layer in front of model endpoints: rate limits, PII detection, payload logging, fallback routing.
- **Online table** — Low-latency replica of a Delta feature table used at inference time.
- **Pay-per-token** — Billing model for FMAPI where you pay per input+output token; shared infra.
- **Payload table** — Auto-generated Delta table where Model Serving writes request/response logs for monitoring and offline eval.
- **Provisioned Throughput** — FMAPI billing model where you reserve dedicated capacity for predictable latency and price.
- **Vector index** — Mosaic AI Vector Search index over a column of embeddings, optionally Delta-synced.

## Apps & operational data

- **app.yaml** — Manifest for a Databricks App declaring command, resources, scopes.
- **Databricks App** — Hosted Streamlit/Dash/Flask/FastAPI/Node web app inside Databricks with workspace OAuth.
- **Lakebase** — Managed Postgres on Databricks; provisioned and autoscale flavors; supports branching and scale-to-zero.
- **Marketplace listing** — A data product, AI model, or notebook published in Databricks Marketplace and delivered via Delta Sharing.

## Networking & identity

- **OAuth M2M / U2M** — Machine-to-machine (service principal client credentials) vs user-to-machine (interactive) OAuth flows for Databricks auth.
- **Private Link** — Cloud-provider private endpoint to reach Databricks control plane and storage privately.
- **SCIM** — Identity sync protocol for users/groups from your IdP into Databricks.

## Legacy / deprecated terms

- **Delta Live Tables (DLT)** — Renamed to *Lakeflow Spark Declarative Pipelines (LDP)*.
- **Workflows** — Renamed to *Lakeflow Jobs*.
- **Lakeview** — Renamed to *AI/BI Dashboards*.
- **Feature Store (workspace)** — Migrated to *Feature Engineering in Unity Catalog*.
