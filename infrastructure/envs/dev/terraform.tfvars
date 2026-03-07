# Dev environment – sensitive values must be passed via environment variables:
#   export TF_VAR_azure_subscription_id="..."
#   export TF_VAR_azure_tenant_id="..."
#   export TF_VAR_azure_client_id="..."
#   export TF_VAR_azure_client_secret="..."
#   export TF_VAR_databricks_host="https://adb-dev.azuredatabricks.net"
#   export TF_VAR_databricks_token="dapi..."
#   export TF_VAR_databricks_account_id="..."

environment            = "dev"
azure_location         = "westeurope"
catalog_name           = "lakehouse_catalog_dev"
storage_account_prefix = "lakehouse"
resource_group_name    = "rg-lakehouse"
