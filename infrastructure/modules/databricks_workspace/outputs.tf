output "workspace_url" {
  description = "Databricks workspace URL"
  value       = "https://${azurerm_databricks_workspace.lakehouse.workspace_url}"
}

output "workspace_id" {
  description = "Databricks workspace ID (numeric)"
  value       = azurerm_databricks_workspace.lakehouse.workspace_id
}

output "workspace_resource_id" {
  description = "Azure resource ID of the Databricks workspace"
  value       = azurerm_databricks_workspace.lakehouse.id
}

output "secret_scope_name" {
  value = databricks_secret_scope.lakehouse.name
}
