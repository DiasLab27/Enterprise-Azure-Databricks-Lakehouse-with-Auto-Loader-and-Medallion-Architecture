output "resource_group_name" {
  description = "Azure Resource Group name"
  value       = azurerm_resource_group.lakehouse.name
}

output "storage_account_name" {
  description = "ADLS Gen2 storage account name"
  value       = module.adls_gen2.storage_account_name
}

output "adls_dfs_endpoint" {
  description = "ADLS Gen2 DFS endpoint (abfss:// base URL)"
  value       = module.adls_gen2.dfs_endpoint
}

output "bronze_abfss_path" {
  description = "abfss:// path for the Bronze container"
  value       = "abfss://bronze@${module.adls_gen2.storage_account_name}.dfs.core.windows.net/"
}

output "silver_abfss_path" {
  description = "abfss:// path for the Silver container"
  value       = "abfss://silver@${module.adls_gen2.storage_account_name}.dfs.core.windows.net/"
}

output "gold_abfss_path" {
  description = "abfss:// path for the Gold container"
  value       = "abfss://gold@${module.adls_gen2.storage_account_name}.dfs.core.windows.net/"
}

output "databricks_workspace_url" {
  description = "Databricks workspace URL"
  value       = module.databricks_workspace.workspace_url
}

output "unity_catalog_metastore_id" {
  description = "Unity Catalog metastore ID"
  value       = module.unity_catalog.metastore_id
}
