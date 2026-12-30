# Read by: 30-workspace
databricks_account_id = "00000000-0000-0000-0000-000000000000" # CHANGE_ME
metastore_id          = null                                   # only if the workspace is not attached to a metastore automatically

serverless_private_connectivity = { enabled = true }

admin_groups = ["platform-admins"]
user_groups  = ["data-engineering", "data-analysts", "data-scientists", "bi-team"]

# From: scripts/tf.sh global 00-bootstrap output identities (prod-data)
data_deployer_application_id = null

secret_scope_name    = "lakehouse-scope"
secret_reader_groups = ["data-engineering"]

# Same access model as governance/grants.sql. Column masks stay there: they need the tables.
catalogs = {
  lakehouse_catalog = {
    comment = "Lakehouse, prod"
    grants = {
      "data-engineering" = ["USE_CATALOG", "CREATE_SCHEMA"]
      "data-analysts"    = ["USE_CATALOG"]
      "data-scientists"  = ["USE_CATALOG"]
      "bi-team"          = ["USE_CATALOG"]
    }
    schemas = {
      bronze_main = {
        comment           = "Raw data, engineers only (PII)"
        managed_container = "bronze"
        grants = {
          "data-engineering" = ["USE_SCHEMA", "SELECT", "MODIFY", "CREATE_TABLE"]
        }
      }
      silver_main = {
        comment           = "Cleansed, deduplicated data"
        managed_container = "silver"
        grants = {
          "data-engineering" = ["USE_SCHEMA", "SELECT", "MODIFY", "CREATE_TABLE", "CREATE_FUNCTION"]
          "data-analysts"    = ["USE_SCHEMA", "SELECT"]
          "data-scientists"  = ["USE_SCHEMA", "SELECT"]
        }
      }
      gold_main = {
        comment           = "Business aggregates"
        managed_container = "gold"
        grants = {
          "data-engineering" = ["USE_SCHEMA", "SELECT", "MODIFY", "CREATE_TABLE", "CREATE_FUNCTION"]
          "data-analysts"    = ["USE_SCHEMA", "SELECT"]
          "data-scientists"  = ["USE_SCHEMA", "SELECT"]
          "bi-team"          = ["USE_SCHEMA", "SELECT"]
        }
      }
      audit = {
        comment = "Pipeline event logs and data quality metrics"
        grants = {
          "data-engineering" = ["USE_SCHEMA", "SELECT"]
        }
      }
    }
  }
}

external_location_grants = {
  bronze = { "data-engineering" = ["READ_FILES", "WRITE_FILES"] }
}

cluster_policies = {
  personal_groups = ["data-engineering", "data-scientists"]
  shared_groups   = ["data-engineering"]
  job_groups      = ["data-engineering"]
}

sql_warehouses = {
  analytics = {
    size         = "2X-Small"
    max_clusters = 3
    use_groups   = ["data-engineering", "data-analysts", "data-scientists", "bi-team"]
  }
}

# Metastore-wide: audit, compute, jobs and query history. billing is always on.
system_schemas = ["access", "compute", "lakeflow", "query"]

# Consumed by databricks/bundle.yml, see scripts/export-bundle-vars.sh
bundle_variables = {
  catalog_name      = "lakehouse_catalog"
  schema_prefix     = "main"
  adls_account_name = "$storage_account_name"
}
