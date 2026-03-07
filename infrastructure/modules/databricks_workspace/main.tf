resource "azurerm_databricks_workspace" "lakehouse" {
  name                        = "dbw-lakehouse-${var.environment}"
  resource_group_name         = var.resource_group_name
  location                    = var.azure_location
  sku                         = "premium"  # required for Unity Catalog
  managed_resource_group_name = "rg-dbw-lakehouse-managed-${var.environment}"

  # Enable managed VNet for network isolation
  custom_parameters {
    no_public_ip                                         = true
    virtual_network_id                                   = var.vnet_id
    public_subnet_name                                   = var.public_subnet_name
    private_subnet_name                                  = var.private_subnet_name
    public_subnet_network_security_group_association_id  = var.public_nsg_association_id
    private_subnet_network_security_group_association_id = var.private_nsg_association_id
    storage_account_name                                 = var.storage_account_name
  }

  tags = {
    Environment = var.environment
    Project     = "azure-lakehouse-platform"
    ManagedBy   = "terraform"
  }
}

# Secret scope backed by Azure Key Vault for cluster ADLS credentials
resource "databricks_secret_scope" "lakehouse" {
  name = "lakehouse-scope"

  keyvault_metadata {
    resource_id = var.key_vault_id
    dns_name    = var.key_vault_uri
  }
}
