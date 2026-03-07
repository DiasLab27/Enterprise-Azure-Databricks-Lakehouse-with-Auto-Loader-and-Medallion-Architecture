resource "azurerm_resource_group" "lakehouse" {
  name     = "${var.resource_group_name}-${var.environment}"
  location = var.azure_location

  tags = merge(var.tags, {
    Environment = var.environment
    Project     = "azure-lakehouse-platform"
    ManagedBy   = "terraform"
  })
}

module "adls_gen2" {
  source = "./modules/adls_gen2"

  environment            = var.environment
  resource_group_name    = azurerm_resource_group.lakehouse.name
  azure_location         = var.azure_location
  storage_account_prefix = var.storage_account_prefix
}

module "azure_rbac" {
  source = "./modules/azure_rbac"

  environment              = var.environment
  storage_account_id       = module.adls_gen2.storage_account_id
  bronze_container_id      = module.adls_gen2.bronze_container_resource_id
  silver_container_id      = module.adls_gen2.silver_container_resource_id
  gold_container_id        = module.adls_gen2.gold_container_resource_id
  metastore_container_id   = module.adls_gen2.metastore_container_resource_id
  databricks_sp_object_id  = var.azure_client_id
}

module "databricks_workspace" {
  source = "./modules/databricks_workspace"

  environment         = var.environment
  resource_group_name = azurerm_resource_group.lakehouse.name
  azure_location      = var.azure_location
  storage_account_id  = module.adls_gen2.storage_account_id

  depends_on = [module.adls_gen2]
}

module "unity_catalog" {
  source = "./modules/unity_catalog"

  environment               = var.environment
  catalog_name              = var.catalog_name
  metastore_storage_account = module.adls_gen2.storage_account_name
  metastore_container       = module.adls_gen2.metastore_container_name
  databricks_host           = var.databricks_host
  workspace_id              = module.databricks_workspace.workspace_id

  depends_on = [module.databricks_workspace, module.azure_rbac]
}
