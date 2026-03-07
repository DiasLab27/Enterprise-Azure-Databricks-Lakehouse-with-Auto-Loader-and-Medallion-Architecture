output "storage_account_name" {
  value = azurerm_storage_account.lakehouse.name
}

output "storage_account_id" {
  value = azurerm_storage_account.lakehouse.id
}

output "dfs_endpoint" {
  value = azurerm_storage_account.lakehouse.primary_dfs_endpoint
}

output "bronze_container_name"    { value = azurerm_storage_data_lake_gen2_filesystem.bronze.name }
output "silver_container_name"    { value = azurerm_storage_data_lake_gen2_filesystem.silver.name }
output "gold_container_name"      { value = azurerm_storage_data_lake_gen2_filesystem.gold.name }
output "metastore_container_name" { value = azurerm_storage_data_lake_gen2_filesystem.metastore.name }

output "bronze_container_resource_id"    { value = azurerm_storage_data_lake_gen2_filesystem.bronze.id }
output "silver_container_resource_id"    { value = azurerm_storage_data_lake_gen2_filesystem.silver.id }
output "gold_container_resource_id"      { value = azurerm_storage_data_lake_gen2_filesystem.gold.id }
output "metastore_container_resource_id" { value = azurerm_storage_data_lake_gen2_filesystem.metastore.id }
