locals {
  # Storage account names must be globally unique, 3-24 chars, lowercase alphanumeric
  storage_account_name = "${var.storage_account_prefix}${var.environment}adls"
  containers = ["bronze", "silver", "gold", "metastore"]
}

resource "azurerm_storage_account" "lakehouse" {
  name                     = local.storage_account_name
  resource_group_name      = var.resource_group_name
  location                 = var.azure_location
  account_tier             = "Standard"
  account_replication_type = "GRS"
  account_kind             = "StorageV2"

  # Enable ADLS Gen2 hierarchical namespace
  is_hns_enabled = true

  # Security hardening
  https_traffic_only_enabled       = true
  min_tls_version                  = "TLS1_2"
  allow_nested_items_to_be_public  = false
  shared_access_key_enabled        = true  # required by Databricks Unity Catalog connector

  blob_properties {
    versioning_enabled       = false
    change_feed_enabled      = true
    last_access_time_enabled = true

    delete_retention_policy {
      days = 30
    }

    container_delete_retention_policy {
      days = 30
    }
  }

  identity {
    type = "SystemAssigned"
  }

  tags = {
    Environment = var.environment
    Project     = "azure-lakehouse-platform"
    ManagedBy   = "terraform"
  }
}

resource "azurerm_storage_data_lake_gen2_filesystem" "bronze" {
  name               = "bronze"
  storage_account_id = azurerm_storage_account.lakehouse.id
}

resource "azurerm_storage_data_lake_gen2_filesystem" "silver" {
  name               = "silver"
  storage_account_id = azurerm_storage_account.lakehouse.id
}

resource "azurerm_storage_data_lake_gen2_filesystem" "gold" {
  name               = "gold"
  storage_account_id = azurerm_storage_account.lakehouse.id
}

resource "azurerm_storage_data_lake_gen2_filesystem" "metastore" {
  name               = "metastore"
  storage_account_id = azurerm_storage_account.lakehouse.id
}

# Create sub-paths in the Bronze filesystem
resource "azurerm_storage_data_lake_gen2_path" "bronze_raw" {
  path               = "raw/transactions"
  filesystem_name    = azurerm_storage_data_lake_gen2_filesystem.bronze.name
  storage_account_id = azurerm_storage_account.lakehouse.id
  resource           = "directory"
}

resource "azurerm_storage_data_lake_gen2_path" "bronze_checkpoints" {
  path               = "_checkpoints/bronze"
  filesystem_name    = azurerm_storage_data_lake_gen2_filesystem.bronze.name
  storage_account_id = azurerm_storage_account.lakehouse.id
  resource           = "directory"
}

# Lifecycle management – archive old Bronze raw files to cool/archive tiers
resource "azurerm_storage_management_policy" "bronze_lifecycle" {
  storage_account_id = azurerm_storage_account.lakehouse.id

  rule {
    name    = "archive-bronze-raw"
    enabled = true

    filters {
      blob_types   = ["blockBlob"]
      prefix_match = ["bronze/raw/"]
    }

    actions {
      base_blob {
        tier_to_cool_after_days_since_modification_greater_than    = 90
        tier_to_archive_after_days_since_modification_greater_than = 365
        delete_after_days_since_modification_greater_than          = 2555  # 7 years
      }
    }
  }
}
