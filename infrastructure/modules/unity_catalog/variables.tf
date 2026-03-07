variable "environment" { type = string }
variable "catalog_name" { type = string }
variable "metastore_storage_account" { type = string }
variable "metastore_container" { type = string }
variable "databricks_host" { type = string; sensitive = true }
variable "workspace_id" { type = string; default = "" }
variable "metastore_owner" { type = string; default = "data-engineering-admins" }
variable "azure_tenant_id" { type = string; sensitive = true; default = "" }
variable "service_principal_client_id" { type = string; sensitive = true; default = "" }
variable "service_principal_client_secret" { type = string; sensitive = true; default = "" }
variable "azure_location" { type = string; default = "westeurope" }
