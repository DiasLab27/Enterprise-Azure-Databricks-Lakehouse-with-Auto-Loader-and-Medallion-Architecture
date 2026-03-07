variable "environment" { type = string }
variable "storage_account_id" { type = string }
variable "bronze_container_id" { type = string }
variable "silver_container_id" { type = string }
variable "gold_container_id" { type = string }
variable "metastore_container_id" { type = string }
variable "databricks_sp_object_id" {
  description = "Service principal client_id used by Databricks"
  type        = string
  sensitive   = true
}
