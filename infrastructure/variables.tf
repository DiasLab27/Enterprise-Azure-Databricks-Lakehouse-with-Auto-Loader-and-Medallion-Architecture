variable "environment" {
  description = "Deployment environment: dev | staging | prod"
  type        = string
  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of: dev, staging, prod."
  }
}

variable "azure_location" {
  description = "Azure region for all resources (e.g. westeurope, eastus)"
  type        = string
  default     = "westeurope"
}

variable "azure_subscription_id" {
  description = "Azure subscription ID"
  type        = string
  sensitive   = true
}

variable "azure_tenant_id" {
  description = "Azure Active Directory tenant ID"
  type        = string
  sensitive   = true
}

variable "azure_client_id" {
  description = "Service principal client (app) ID for Terraform authentication"
  type        = string
  sensitive   = true
}

variable "azure_client_secret" {
  description = "Service principal client secret for Terraform authentication"
  type        = string
  sensitive   = true
}

variable "databricks_host" {
  description = "Databricks workspace URL (e.g. https://adb-xxxx.azuredatabricks.net)"
  type        = string
  sensitive   = true
}

variable "databricks_token" {
  description = "Databricks personal access token or service principal token"
  type        = string
  sensitive   = true
}

variable "databricks_account_id" {
  description = "Databricks account ID (used for Unity Catalog metastore)"
  type        = string
  sensitive   = true
}

variable "catalog_name" {
  description = "Unity Catalog catalog name"
  type        = string
  default     = "lakehouse_catalog"
}

variable "storage_account_prefix" {
  description = "Prefix for the ADLS Gen2 storage account name (3-11 lowercase alphanumeric)"
  type        = string
  default     = "lakehouse"
}

variable "resource_group_name" {
  description = "Name of the Azure Resource Group"
  type        = string
  default     = "rg-lakehouse"
}

variable "tags" {
  description = "Additional resource tags"
  type        = map(string)
  default     = {}
}
