# Read by: 20-platform
subscription_id = "00000000-0000-0000-0000-000000000000" # CHANGE_ME

network = {
  address_space = "10.10.32.0/20" # must not overlap with other environments or on-premises
  egress_mode   = "nat_gateway"   # or "firewall" with firewall_private_ip and hub_virtual_network_id
}

data_lake = {
  containers          = ["bronze", "silver", "gold"] # unity-catalog is always added
  replication_type    = "GZRS"
  file_events_enabled = true

  # Raw landing files only. Never tier or expire a path that holds Delta tables.
  lifecycle_rules = {
    landing-files = {
      prefixes          = ["bronze/raw/"]
      cool_after_days   = 90
      delete_after_days = 2555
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
  log_retention_days = 365
  alert_emails       = ["CHANGE_ME@example.com"]
  monthly_budget     = 3000 # billing currency; null = no budget
}

workspace = {
  private_link_enabled          = true # clusters reach the control plane privately
  public_network_access_enabled = true # false = users AND the CI runner must be on the private network

  # Card data in scope of PCI DSS: extra cost, and removing a standard later recreates the workspace.
  # compliance_security_profile_standards = ["PCI_DSS"]
}
