# Architecture Decision Records (ADRs) – Azure Databricks Lakehouse

---

## ADR-001 – Auto Loader (`cloudFiles`) for Bronze Ingestion

**Date**: 2024-01-15  
**Status**: Accepted

### Context
The Bronze layer needs to ingest large credit card transaction CSV files from ADLS Gen2
efficiently, incrementally, and with automatic schema evolution support.

### Decision
Use **Databricks Auto Loader** (`spark.readStream.format("cloudFiles")`) with
`cloudFiles.format = "csv"` instead of `spark.read.csv`.

### Alternatives Considered
| Alternative | Rejected Reason |
|---|---|
| `spark.read.csv` (batch) | Full directory scan on every run – degrades at scale; no incremental state |
| Azure Data Factory copy activity | External orchestration layer adds complexity; no native DLT integration |
| Azure Event Hubs + Kafka | Over-engineered for batch-daily CSV files; adds streaming infrastructure cost |

### Consequences
- **Incremental processing**: Auto Loader checkpoints which files have been processed – zero re-ingestion
- **Schema evolution**: the rescue column keeps unexpected CSV columns in `_rescued_data`
- **DLT native**: Auto Loader is natively compatible with `@dlt.table` streaming decorators
- **CSV specifics**: with an explicit schema, the rescue column must be requested with `rescuedDataColumn`
- **Future upgrade path**: Switching to Event Grid file notifications (`cloudFiles.useNotifications=true`) requires no code change, only config

---

## ADR-002 – Azure DevOps (not GitHub Actions) for CI/CD

**Date**: 2024-01-15  
**Status**: Accepted

### Context
The organisation already uses Azure DevOps for all project management and CI/CD. The
pipeline must deploy DABs bundles automatically on merge to main.

### Decision
Use **Azure Pipelines** (`azure-pipelines.yml`): Validate → Dev → Staging → Prod. Dev and Staging
are deployed, run and tested before the next stage.

### Alternatives Considered
| Alternative | Rejected Reason |
|---|---|
| GitHub Actions | Does not integrate with the existing Azure DevOps project tracking |
| Databricks CLI in shell scripts | No approval gates, no test result publishing, no environment isolation |
| Azure DevOps Release Pipelines | Classic (non-YAML) pipelines are deprecated; YAML preferred |

### Consequences
- Approval gates on the `data-staging` and `data-prod` environments enforce change management
- Test results and coverage published natively in Azure DevOps
- Sign-in uses workload identity federation: no Databricks token or password is stored
- CI runs unit tests on every PR; integration tests run only after dev deploy

---

## ADR-003 – ADLS Gen2 (not Azure Blob Storage) for Data Lake

**Date**: 2024-01-18  
**Status**: Accepted

### Context
Azure offers two storage services that can host CSV/Parquet/Delta files: Azure Blob
Storage and ADLS Gen2 (hierarchical namespace enabled).

### Decision
Use **ADLS Gen2** with hierarchical namespace (`is_hns_enabled = true`).

### Alternatives Considered
| Alternative | Rejected Reason |
|---|---|
| Azure Blob Storage (flat namespace) | No directory-level RBAC; no rename/move operations (breaks Delta log compaction) |
| Azure Files | Block storage, not object storage – wrong abstraction |

### Consequences
- Directory-level ACLs enable fine-grained RBAC per container (Bronze/Silver/Gold)
- `abfss://` scheme required (vs. `wasbs://`) – all paths use the DFS endpoint
- `HIERARCHICAL NAMESPACE` cannot be enabled after account creation – must be set at provisioning

---

## ADR-004 – No FX Conversion in Silver (All Amounts are USD)

**Date**: 2024-01-20  
**Status**: Accepted

### Context
The `credit_card_transactions.csv` dataset contains only US-based transactions. All
`amt` values are already denominated in **USD**. The original toy-example design included
a EUR-centric FX conversion step; this is no longer applicable.

### Decision
**Remove FX conversion from the Silver layer.** `amount_usd` is a direct passthrough
of `amt`. No currency column exists in the source; no exchange-rate lookup is needed.

### Alternatives Considered
| Alternative | Rejected Reason |
|---|---|
| EUR normalisation (previous design) | Irrelevant – source is US-only, all values already in USD |
| Dynamic FX from an external API | Adds API dependency; no need since currency is uniform |
| Storing both `amt` and `amount_usd` | Retained for schema consistency and downstream clarity |

### Consequences
- Silver is simpler: no `currency` column, no FX rate table dependency
- `amount_usd = amt` (rename only)
- `is_high_value = (amt >= $500)` – threshold set lower than EUR equivalent to reflect typical US credit card fraud patterns
- If the source is extended to international transactions, re-introduce FX conversion at this layer

---

## ADR-005 – Azure Key Vault for Databricks Secrets

**Date**: 2024-01-22  
**Status**: Accepted

### Context
The Gold pipeline needs the key of the card token. Storage access needs no secret: it goes
through Unity Catalog and a managed identity. Secrets must not be in plain text in any YAML or code file.

### Decision
Use **Databricks secret scope backed by Azure Key Vault** (`databricks_secret_scope`
with `keyvault_metadata`).

### Alternatives Considered
| Alternative | Rejected Reason |
|---|---|
| Databricks native secret scope | Not backed by Azure RBAC – harder to audit and rotate |
| Hard-coded in cluster YAML | Catastrophic security risk |

### Consequences
- The key is referenced as `{{secrets/lakehouse-scope/card-token-key}}` in the pipeline YAML
- Secret rotation in Key Vault is instantly reflected in Databricks
- Requires `premium` Databricks SKU (already required for Unity Catalog)

---

## ADR-006 – Premium SKU for Databricks Workspace

**Date**: 2024-01-22  
**Status**: Accepted

### Context
Multiple features are required that depend on the workspace tier.

### Decision
Use **Premium SKU** (`sku = "premium"`) for the Azure Databricks workspace.

### Feature requirements matrix

| Feature | Standard | Premium |
|---|---|---|
| Unity Catalog | No | Yes |
| Key Vault secret scope | No | Yes |
| No-public-IP (private endpoint) | No | Yes |
| Table ACLs / column masking | No | Yes |
| Audit logs | Limited | Full |

### Consequences
- Higher cost than Standard (~25% premium) – justified by Unity Catalog and PCI-DSS security requirements
- Cannot downgrade SKU after creation – must recreate workspace
- Column masking on `cc_num` (PAN) and `cardholder_name` requires Premium tier

---

## ADR-007 – SCD Type 1 for Silver Deduplication

**Date**: 2024-01-25  
**Status**: Accepted

### Decision
Use **SCD Type 1** (latest value overwrite) via DLT `APPLY CHANGES`, keyed on
`trans_num`, sequenced by `transaction_ts` (parsed from `trans_date_trans_time`).

### Alternatives Considered
| Alternative | Rejected Reason |
|---|---|
| SCD Type 2 (history) | Would triple table size; historical corrections not a business requirement |
| Append-only with dedup at query time | Expensive for BI queries; poor performance |
| Manual merge logic | Error-prone; DLT's `APPLY CHANGES` is the correct abstraction |

### Consequences
- Silver contains exactly one row per `trans_num` at all times
- If the same `trans_num` appears in multiple CSV drops (correction scenario), the latest wins
- Gold aggregations remain consistent because they do a full recompute on each run
- If SCD Type 2 history is needed in future, change `stored_as_scd_type=1` to `stored_as_scd_type=2`

---

## ADR-008 – Haversine Distance as Fraud Signal Feature

**Date**: 2024-01-28  
**Status**: Accepted

### Context
The dataset contains both cardholder geolocation (`lat`, `long`) and merchant
geolocation (`merch_lat`, `merch_long`). Geographic distance between cardholder and
merchant is a well-known proxy feature for fraud detection (unusually large distances
suggest card-not-present fraud or cloned card use).

### Decision
Compute **`distance_km`** in the Silver layer using the Haversine formula implemented
natively in PySpark (`F.sin`, `F.cos`, `F.asin`, `F.sqrt`).

### Alternatives Considered
| Alternative | Rejected Reason |
|---|---|
| Python UDF for Haversine | Native PySpark functions avoid the Python serialisation overhead of a UDF |
| Storing only raw lat/long in Silver | Forces every downstream consumer to re-implement the formula |
| Using `geopy` library | External dependency; UDF overhead; not needed given PySpark math functions |

### Consequences
- `distance_km` is available in Silver for ML feature stores and BI dashboards
- Computation is vectorised via Catalyst – no performance penalty
- Cardholder raw coordinates (`lat`, `long`) are **retained in Silver** (RESTRICTED) because they are the input to this derivation; the derived `distance_km` is CONFIDENTIAL (not directly identifying)

---

## ADR-009 – PII Reduction Strategy in Silver

**Date**: 2024-01-28  
**Status**: Accepted

### Context
The source CSV contains multiple high-risk PII fields: `first`, `last`, `street`, `zip`,
`dob`. These must not flow into Gold tables or be accessible to analysts without masking.

### Decision
Apply a **PII reduction** pattern in Silver:
1. Drop `first`, `last`, `street`, `zip` – replaced by `cardholder_name = first + last` (less granular)
2. Drop `dob` – replaced by `age_years = floor(days_since_dob / 365.25)` (less identifying)
3. Retain `cc_num` as the cardholder key in Silver but apply a **Unity Catalog column mask** (`************XXXX`) for non-DE roles
4. Apply a column mask on `cardholder_name` for non-analyst roles

### Consequences
- Gold tables contain no raw PII (no exact name, address, DOB, or full PAN)
- Analysts can query Silver with masked identifiers
- Data engineers have full access for debugging and reprocessing
- An erasure must cover every table that holds the card number, not only Silver: see the last decision of this page

---

## ADR-010 – Card token in Gold

**Date**: 2026-12-30  
**Status**: Accepted

### Context
`cardholder_360` held the full card number, protected by a mask only. Gold has the widest access.

### Decision
Replace the card number with a **keyed hash** in the Gold pipeline. The key comes from the secret scope.

### Alternatives Considered
| Alternative | Rejected Reason |
|---|---|
| Mask only | The number is still stored, and one wrong grant reveals it |
| Hash without a key | Card numbers are few enough to be tried one by one |
| External token service | Stronger, but one more service to operate. Possible later |

### Consequences
- Gold holds no card number and no name
- Indicators can still be joined by cardholder
- The key must be saved: a new key gives new tokens
- The pipeline identity must belong to `data-engineering`, otherwise it reads masked numbers

---

## ADR-011 – The most recent file wins

**Date**: 2026-12-30  
**Status**: Accepted

### Context
Two versions of a transaction were ordered by transaction time. A correction usually keeps
the same time, so the result was not predictable.

### Decision
Order the versions by **file modification time**, then by transaction time.

### Alternatives Considered
| Alternative | Rejected Reason |
|---|---|
| Load time | Identical for all files after a full refresh |
| Version number in the source | Best option, but the source has none |

### Consequences
- A correction sent in a later file is always applied
- An old file that is sent again counts as the most recent

---

## ADR-012 – Erasure in every table

**Date**: 2026-12-30  
**Status**: Accepted

### Context
An erasure request must remove a cardholder from the source files, Bronze, quarantine, Silver and Gold.
Silver follows Bronze as a stream, and a stream stops when rows are deleted in its source.

### Decision
Delete the rows in each table with **one script**, from Bronze to Silver, then recompute Gold.
The streams ignore deletions (`skipChangeCommits`), so the daily job continues.

### Alternatives Considered
| Alternative | Rejected Reason |
|---|---|
| Full refresh after cleaning the files | Reads the full history again for one person |
| Delete in Silver only | The data stays in Bronze and comes back at the next full refresh |
| One encryption key per cardholder, destroyed on request | Strong, but heavy key management for a batch platform |

### Consequences
- Any other deletion or update made by hand in Bronze is ignored by Silver too
- The rows leave the queries at once, and the files after a delay: see the [procedure](../governance/erasure_procedure.md)
- Searches by card number read more files, because the number is not in the table statistics
- Source files are rewritten by hand
