variable "environment" { type = string }
variable "resource_group_name" { type = string }
variable "azure_location" { type = string }
variable "storage_account_id" { type = string }
variable "storage_account_name" { type = string; default = "" }
variable "vnet_id" { type = string; default = "" }
variable "public_subnet_name" { type = string; default = "" }
variable "private_subnet_name" { type = string; default = "" }
variable "public_nsg_association_id" { type = string; default = "" }
variable "private_nsg_association_id" { type = string; default = "" }
variable "key_vault_id" { type = string; default = "" }
variable "key_vault_uri" { type = string; default = "" }
