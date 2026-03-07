-- =============================================================================
-- Unity Catalog Setup Script – Azure Databricks Lakehouse Platform
-- Run once per environment by a Databricks account admin.
-- Requires: Unity Catalog metastore already attached to the workspace.
-- =============================================================================

-- 1. Create the catalog
CREATE CATALOG IF NOT EXISTS lakehouse_catalog
  COMMENT 'Central catalog for the Azure Databricks Lakehouse Platform';

USE CATALOG lakehouse_catalog;

-- 2. Medallion layer schemas
CREATE SCHEMA IF NOT EXISTS bronze_main
  COMMENT 'Bronze layer: raw credit card transactions ingested via Auto Loader from ADLS Gen2 – no transformations';

CREATE SCHEMA IF NOT EXISTS silver_main
  COMMENT 'Silver layer: cleansed, deduplicated, enriched credit card transactions (age, distance_km, cardholder_name, is_fraud_flag)';

CREATE SCHEMA IF NOT EXISTS gold_main
  COMMENT 'Gold layer: daily_fraud_summary, cardholder_360, merchant_performance – no raw PII';

-- 3. Audit schema
CREATE SCHEMA IF NOT EXISTS audit
  COMMENT 'Audit tables: DLT event logs, pipeline run history, data quality metrics';
"""
Bronze Layer – Auto Loader Ingestion Pipeline (Delta Live Tables)

Uses Databricks Auto Loader (cloudFiles) to continuously and incrementally
ingest credit card transaction CSV files from ADLS Gen2 into a Bronze Delta
table.

Source: credit_card_transactions.csv (1.3M rows, 24 columns)
  Key fields: trans_num (PK), cc_num (cardholder PII), amt, is_fraud flag,
              trans_date_trans_time, merchant, category, state

Key Auto Loader advantages over spark.read.csv:
  - Automatic file discovery with change-data capture on ADLS Gen2
  - Schema inference + schema evolution with mergeSchema
  - Checkpointing ensures exactly-once file processing across runs
  - Scales to millions of files without listing overhead (file notification mode)
"""
import dlt
from pyspark.sql import functions as F
from pyspark.sql.types import (
    DoubleType,
    IntegerType,
    LongType,
    StringType,
    StructField,
    StructType,
)

# ---------------------------------------------------------------------------
# Runtime configuration (injected via DLT pipeline settings)
# ---------------------------------------------------------------------------
ADLS_SOURCE_PATH = spark.conf.get(
    "adls_source_path",
    "abfss://bronze@lakehousestorage.dfs.core.windows.net/raw/credit_card_transactions/",
)
CHECKPOINT_PATH = spark.conf.get(
    "checkpoint_path",
    "abfss://bronze@lakehousestorage.dfs.core.windows.net/_checkpoints/bronze/",
)

# Explicit schema prevents inference cost on every trigger and enforces contract.
# Column order mirrors the CSV header exactly so positional mapping is unambiguous.
RAW_SCHEMA = StructType(
    [
        StructField("Unnamed: 0",            StringType(),  True),   # pandas row index – dropped downstream
        StructField("trans_date_trans_time", StringType(),  True),
        StructField("cc_num",               StringType(),  True),   # cardholder PK (PII)
        StructField("merchant",             StringType(),  True),
        StructField("category",             StringType(),  True),
        StructField("amt",                  DoubleType(),  True),
        StructField("first",               StringType(),  True),   # PII
        StructField("last",                StringType(),  True),   # PII
        StructField("gender",              StringType(),  True),
        StructField("street",              StringType(),  True),   # PII
        StructField("city",               StringType(),  True),
        StructField("state",              StringType(),  True),
        StructField("zip",                StringType(),  True),    # PII
        StructField("lat",                DoubleType(),  True),
        StructField("long",               DoubleType(),  True),
        StructField("city_pop",           LongType(),    True),
        StructField("job",                StringType(),  True),
        StructField("dob",                StringType(),  True),    # PII
        StructField("trans_num",          StringType(),  True),   # transaction PK
        StructField("unix_time",          LongType(),    True),
        StructField("merch_lat",          DoubleType(),  True),
        StructField("merch_long",         DoubleType(),  True),
        StructField("is_fraud",           IntegerType(), True),
        StructField("merch_zipcode",      StringType(),  True),
    ]
)

_VALID_CATEGORIES = (
    "'entertainment','food_dining','gas_transport','grocery_net','grocery_pos',"
    "'health_fitness','home','kids_pets','misc_net','misc_pos','personal_care',"
    "'shopping_net','shopping_pos','travel'"
)


# ---------------------------------------------------------------------------
# Step 1 – Auto Loader streaming source (raw, no expectations)
# ---------------------------------------------------------------------------
@dlt.table(
    name="raw_transactions",
    comment="Raw credit card transactions ingested from ADLS Gen2 via Auto Loader – no transformations applied.",
    table_properties={
        "quality": "bronze",
        "pipelines.autoOptimize.managed": "true",
        "delta.autoOptimize.optimizeWrite": "true",
    },
)
def raw_transactions():
    return (
        spark.readStream.format("cloudFiles")
        # -- Auto Loader options -----------------------------------------------
        .option("cloudFiles.format", "csv")
        .option("cloudFiles.schemaLocation", CHECKPOINT_PATH)
        .option("cloudFiles.inferColumnTypes", "false")   # use explicit schema
        .option("cloudFiles.schemaEvolutionMode", "rescue")  # new cols → _rescued_data
        .option("cloudFiles.useNotifications", "false")   # directory listing mode
        .option("cloudFiles.includeExistingFiles", "true")
        # -- CSV options -------------------------------------------------------
        .option("header", "true")
        .option("multiLine", "false")
        .option("mode", "PERMISSIVE")
        .schema(RAW_SCHEMA)
        .load(ADLS_SOURCE_PATH)
        # -- Audit columns -----------------------------------------------------
        .withColumn("_ingest_ts", F.current_timestamp())
        .withColumn("_source_file", F.col("_metadata.file_path"))
        .withColumn("year", F.year(F.current_date()))
        .withColumn("month", F.month(F.current_date()))
        # Drop the pandas row-index column (no analytical value)
        .drop("Unnamed: 0")
    )


# ---------------------------------------------------------------------------
# Step 2 – Validated Bronze table (DLT Expectations = Data Quality gate)
# ---------------------------------------------------------------------------
@dlt.table(
    name="bronze_transactions",
    comment="Validated Bronze credit card transactions with DLT expectations enforced. "
    "Violations are tracked in the DLT event log.",
    partition_cols=["year", "month"],
    table_properties={
        "quality": "bronze",
        "pipelines.autoOptimize.managed": "true",
        "delta.autoOptimize.optimizeWrite": "true",
        "delta.autoOptimize.autoCompact": "true",
    },
)
@dlt.expect_or_drop("valid_trans_num", "trans_num IS NOT NULL")
@dlt.expect_or_drop("valid_cc_num",    "cc_num IS NOT NULL")
@dlt.expect("non_negative_amount",     "amt >= 0")
@dlt.expect("valid_is_fraud",          "is_fraud IN (0, 1)")
@dlt.expect("valid_gender",            "gender IN ('M', 'F')")
@dlt.expect("valid_category",          f"category IN ({_VALID_CATEGORIES})")
def bronze_transactions():
    return (
        dlt.read_stream("raw_transactions")
        .withColumn(
            "amt",
            F.when(F.col("amt").isNull(), F.lit(0.0)).otherwise(F.col("amt")),
        )
        .withColumn("category", F.lower(F.trim(F.col("category"))))
        .withColumn("state",    F.upper(F.trim(F.col("state"))))
        .withColumn("gender",   F.upper(F.trim(F.col("gender"))))
        .withColumn("_bronze_ts", F.current_timestamp())
    )


# ---------------------------------------------------------------------------
# Step 3 – Quarantine table for records failing hard expectations
# ---------------------------------------------------------------------------
@dlt.table(
    name="bronze_transactions_quarantine",
    comment="Records with missing primary keys (trans_num or cc_num) stored for "
    "manual review or reprocessing.",
    table_properties={"quality": "quarantine"},
)
def bronze_transactions_quarantine():
    return (
        dlt.read_stream("raw_transactions")
        .where("trans_num IS NULL OR cc_num IS NULL")
        .withColumn("_quarantine_reason", F.lit("missing_primary_key"))
        .withColumn("_quarantine_ts", F.current_timestamp())
    )

-- 4. DLT Data Quality metrics table
CREATE TABLE IF NOT EXISTS audit.dlt_data_quality_metrics (
    pipeline_name   STRING    NOT NULL,
    pipeline_layer  STRING    NOT NULL COMMENT 'bronze | silver | gold',
    table_name      STRING    NOT NULL,
    expectation     STRING    NOT NULL,
    passed_count    BIGINT,
    failed_count    BIGINT,
    dropped_count   BIGINT,
    run_date        DATE      NOT NULL,
    run_ts          TIMESTAMP NOT NULL
)
USING DELTA
COMMENT 'Aggregated DLT expectation results per pipeline run'
PARTITIONED BY (run_date);

-- 5. Auto Loader schema tracking table (managed by DLT internally, but visible here)
--    DLT writes schema evolution records into _rescued_data; surfacing them is useful.
CREATE TABLE IF NOT EXISTS audit.autoloader_schema_evolution (
    table_name          STRING,
    detected_ts         TIMESTAMP,
    old_schema          STRING,
    new_schema          STRING,
    _rescued_data_count BIGINT,
    run_date            DATE
)
USING DELTA
COMMENT 'Tracks Auto Loader schema evolution events for Bronze tables'
PARTITIONED BY (run_date);

-- 6. External location pointing to ADLS Gen2 Bronze container
--    The storage credential must be created first (done by Terraform / UI)
CREATE EXTERNAL LOCATION IF NOT EXISTS bronze_adls_location
  URL 'abfss://bronze@lakehousestoragedev.dfs.core.windows.net/'
  WITH (STORAGE CREDENTIAL lakehouse_uc_access)
  COMMENT 'External location for the Bronze ADLS Gen2 container';
