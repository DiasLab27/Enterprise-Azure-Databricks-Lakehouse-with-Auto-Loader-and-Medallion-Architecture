"""
Shared configuration and utilities for the Azure Lakehouse DLT pipelines.
"""
from __future__ import annotations

import os
from dataclasses import dataclass, field
from typing import Dict, Optional


@dataclass
class PipelineConfig:
    """Runtime configuration resolved from DLT pipeline settings / Spark conf."""

    catalog_name: str
    adls_account_name: str
    adls_bronze_container: str
    adls_source_path: str
    checkpoint_path: str
    bronze_schema: str
    silver_schema: str
    gold_schema: str
    pipeline_layer: str
    extra: Dict[str, str] = field(default_factory=dict)

    @classmethod
    def from_spark_conf(cls, spark) -> "PipelineConfig":
        def get(key: str, default: str = "") -> str:
            try:
                return spark.conf.get(key)
            except Exception:
                return os.environ.get(key, default)

        catalog_name = get("catalog_name", "lakehouse_catalog")
        schema_prefix = get("schema_name", "main")
        adls_account = get("adls_account_name", "lakehousestorage")
        bronze_container = get("adls_bronze_container", "bronze")

        base_abfss = f"abfss://{bronze_container}@{adls_account}.dfs.core.windows.net"

        return cls(
            catalog_name=catalog_name,
            adls_account_name=adls_account,
            adls_bronze_container=bronze_container,
            adls_source_path=get(
                "adls_source_path",
                f"{base_abfss}/raw/credit_card_transactions/",
            ),
            checkpoint_path=get(
                "checkpoint_path",
                f"{base_abfss}/_checkpoints/bronze/",
            ),
            bronze_schema=get("bronze_schema", f"bronze_{schema_prefix}"),
            silver_schema=get("silver_schema", f"silver_{schema_prefix}"),
            gold_schema=get("gold_schema", f"gold_{schema_prefix}"),
            pipeline_layer=get("pipeline_layer", "bronze"),
        )

    def abfss(self, container: str, path: str = "") -> str:
        """Build an abfss:// path for the given container and optional sub-path."""
        return f"abfss://{container}@{self.adls_account_name}.dfs.core.windows.net/{path}"

    def bronze_table(self, table: str) -> str:
        return f"{self.catalog_name}.{self.bronze_schema}.{table}"

    def silver_table(self, table: str) -> str:
        return f"{self.catalog_name}.{self.silver_schema}.{table}"

    def gold_table(self, table: str) -> str:
        return f"{self.catalog_name}.{self.gold_schema}.{table}"


# ---------------------------------------------------------------------------
# Shared schema & column constants
# ---------------------------------------------------------------------------

# DDL string used for documentation / SQL scripts; the actual StructType lives
# in the pipeline files to keep imports self-contained.
RAW_CSV_SCHEMA = """
    `Unnamed: 0`          STRING,
    trans_date_trans_time STRING,
    cc_num                STRING,
    merchant              STRING,
    category              STRING,
    amt                   DOUBLE,
    first                 STRING,
    last                  STRING,
    gender                STRING,
    street                STRING,
    city                  STRING,
    state                 STRING,
    zip                   STRING,
    lat                   DOUBLE,
    long                  DOUBLE,
    city_pop              LONG,
    job                   STRING,
    dob                   STRING,
    trans_num             STRING,
    unix_time             LONG,
    merch_lat             DOUBLE,
    merch_long            DOUBLE,
    is_fraud              INT,
    merch_zipcode         STRING
"""

VALID_CATEGORIES = (
    "entertainment",
    "food_dining",
    "gas_transport",
    "grocery_net",
    "grocery_pos",
    "health_fitness",
    "home",
    "kids_pets",
    "misc_net",
    "misc_pos",
    "personal_care",
    "shopping_net",
    "shopping_pos",
    "travel",
)

BRONZE_PARTITION_COLS = ["year", "month"]
SILVER_PARTITION_COLS = ["transaction_date"]
GOLD_PARTITION_COLS = ["report_date"]
