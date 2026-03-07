# Fetch the Databricks service principal from Azure AD
data "azuread_service_principal" "databricks_sp" {
  client_id = var.databricks_sp_object_id
}

# ---------------------------------------------------------------------------
# Storage Blob Data Contributor – grants Databricks full read/write on ADLS
# ---------------------------------------------------------------------------
resource "azurerm_role_assignment" "databricks_bronze_contributor" {
  scope                = var.bronze_container_id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = data.azuread_service_principal.databricks_sp.object_id
}

resource "azurerm_role_assignment" "databricks_silver_contributor" {
  scope                = var.silver_container_id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = data.azuread_service_principal.databricks_sp.object_id
}

resource "azurerm_role_assignment" "databricks_gold_contributor" {
  scope                = var.gold_container_id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = data.azuread_service_principal.databricks_sp.object_id
}

resource "azurerm_role_assignment" "databricks_metastore_contributor" {
  scope                = var.metastore_container_id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = data.azuread_service_principal.databricks_sp.object_id
}

# ---------------------------------------------------------------------------
# Storage Blob Data Reader – Unity Catalog access to the whole storage account
# ---------------------------------------------------------------------------
resource "azurerm_role_assignment" "uc_storage_reader" {
  scope                = var.storage_account_id
  role_definition_name = "Storage Blob Data Reader"
  principal_id         = data.azuread_service_principal.databricks_sp.object_id
}

# ---------------------------------------------------------------------------
# Azure Databricks built-in RBAC groups
# (Databricks workspace-level permissions are managed via governance/grants.sql)
# ---------------------------------------------------------------------------
resource "databricks_group" "data_engineering" {
  display_name = "data-engineering"
}

resource "databricks_group" "data_analysts" {
  display_name = "data-analysts"
}

resource "databricks_group" "data_scientists" {
  display_name = "data-scientists"
}

resource "databricks_group" "bi_team" {
  display_name = "bi-team"
}
