# Read by: 20-platform
subscription_id = "00000000-0000-0000-0000-000000000000" # CHANGE_ME

network = {
  address_space = "10.10.16.0/20" # must not overlap with other environments or on-premises
  egress_mode   = "nat_gateway"   # or "firewall" with firewall_private_ip and hub_virtual_network_id
}

data_lake = {
  containers          = ["bronze", "silver", "gold"] # unity-catalog is always added
  replication_type    = "ZRS"
  file_events_enabled = true

  # Raw landing files only. Never tier or expire a path that holds Delta tables.
  lifecycle_rules = {
    landing-files = {
      prefixes          = ["bronze/raw/"]
      cool_after_days   = 30
      delete_after_days = 90
    }
  }
}

key_vault = {
  # clusters.yml reads {{secrets/lakehouse-scope/...}}, which only a secret scope provides.
  # Move to "unity_catalog" once that cluster stops using a service principal secret.
  integration                   = "secret_scope"
  secrets_officer_principal_ids = {} # label => Entra object ID of the group that manages secrets
}

monitoring = {
  log_retention_days = 30
  alert_emails       = ["CHANGE_ME@example.com"]
  monthly_budget     = 500 # billing currency; null = no budget
}
