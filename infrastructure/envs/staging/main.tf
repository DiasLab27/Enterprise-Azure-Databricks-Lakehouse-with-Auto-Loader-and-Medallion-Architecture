module "lakehouse" {
  source = "../../"

  environment            = "staging"
  azure_location         = "westeurope"
  azure_subscription_id  = var.azure_subscription_id
  azure_tenant_id        = var.azure_tenant_id
  azure_client_id        = var.azure_client_id
  azure_client_secret    = var.azure_client_secret
  databricks_host        = var.databricks_host
  databricks_token       = var.databricks_token
  databricks_account_id  = var.databricks_account_id
  catalog_name           = "lakehouse_catalog_staging"
  storage_account_prefix = "lakehouse"
  resource_group_name    = "rg-lakehouse"
}
