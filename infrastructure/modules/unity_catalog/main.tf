resource "databricks_metastore" "lakehouse" {
  name = "lakehouse-metastore-${var.environment}"
  # ADLS Gen2 as the metastore root storage
  storage_root  = "abfss://metastore@${var.metastore_storage_account}.dfs.core.windows.net/unity-catalog"
  owner         = var.metastore_owner
  force_destroy = var.environment != "prod"
  region        = var.azure_location
}

resource "databricks_metastore_data_access" "lakehouse" {
  metastore_id = databricks_metastore.lakehouse.id
  name         = "lakehouse-uc-access-${var.environment}"

  azure_service_principal {
    directory_id   = var.azure_tenant_id
    application_id = var.service_principal_client_id
    client_secret  = var.service_principal_client_secret
  }

  is_default = true
}

resource "databricks_metastore_assignment" "lakehouse" {
  metastore_id         = databricks_metastore.lakehouse.id
  workspace_id         = var.workspace_id
  default_catalog_name = var.catalog_name
}

resource "databricks_catalog" "lakehouse" {
  metastore_id = databricks_metastore.lakehouse.id
  name         = var.catalog_name
  comment      = "Lakehouse catalog – ${var.environment} environment"

  depends_on = [databricks_metastore_assignment.lakehouse]
}

resource "databricks_schema" "bronze" {
  catalog_name = databricks_catalog.lakehouse.name
  name         = "bronze_main"
  comment      = "Bronze layer: raw data ingested via Auto Loader from ADLS Gen2"
}

resource "databricks_schema" "silver" {
  catalog_name = databricks_catalog.lakehouse.name
  name         = "silver_main"
  comment      = "Silver layer: cleansed, deduplicated, and type-cast data"
}

resource "databricks_schema" "gold" {
  catalog_name = databricks_catalog.lakehouse.name
  name         = "gold_main"
  comment      = "Gold layer: business-level aggregations and KPIs"
}

resource "databricks_external_location" "bronze_adls" {
  name            = "bronze-adls-${var.environment}"
  url             = "abfss://bronze@${var.metastore_storage_account}.dfs.core.windows.net/"
  credential_name = databricks_metastore_data_access.lakehouse.name
  comment         = "External location for ADLS Gen2 Bronze container"
}
