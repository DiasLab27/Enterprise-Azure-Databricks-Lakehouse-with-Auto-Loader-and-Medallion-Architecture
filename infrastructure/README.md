# Azure Databricks infrastructure framework

Terraform template for a secured Azure Databricks lakehouse: network, storage, identities, workspace, Unity Catalog, compute policies, monitoring and CI/CD. A project is configured in `envs/`. The code in `stacks/` and `modules/` does not change from one project to the next.

## Layers

Each layer has its own state, and each environment has its own state container.

| Stack | Creates | Run by | How often |
|---|---|---|---|
| `00-bootstrap` | Terraform state storage, deployment identities (no password) | Subscription Owner | Once |
| `10-account` | Entra groups and service principals in the Databricks account, metastore if the region has none | Databricks account admin | Once per region |
| `20-platform` | Resource group, VNet, private endpoints, data lake, Key Vault, workspace, logs, budget, locks | CI | Per environment |
| `30-workspace` | Unity Catalog, grants, cluster policies, SQL warehouses, secrets, serverless connectivity | CI | Per environment |

`30-workspace` is separate from `20-platform` because the Databricks provider needs a workspace that already exists. Jobs, pipelines and notebooks do not belong here: they are deployed with Declarative Automation Bundles.

```
infrastructure/
├── stacks/     the four layers (root modules)
├── modules/    building blocks used by the stacks
├── envs/       configuration: global/, dev/, staging/, prod/, and _template/ for new ones
├── scripts/    tf.sh (every Terraform command goes through it), bootstrap, tests, helpers
└── ci/         Azure DevOps pipeline
```

## Start a new project

**You need** Terraform 1.9 or later, the Azure CLI, `jq`, the Owner role on the target subscriptions, and a Databricks account admin. Use bash on Linux, macOS or WSL.

Copy `infrastructure/` into the new repository, along with the Terraform section of the root `.gitignore`. Then delete `envs/dev`, `envs/staging` and `envs/prod`, which belong to the credit card lakehouse, and create yours:

```bash
scripts/new-env.sh sales dev  10.20.0.0/20
scripts/new-env.sh sales prod 10.20.16.0/20 --production
```

Every value to replace is marked `CHANGE_ME` or is an all-zero ID. `tf.sh` refuses to run while one remains.

### 1. Bootstrap

Fill in `envs/global/bootstrap.tfvars`, then:

```bash
az login
scripts/bootstrap.sh
```

This writes the `envs/*/backend.hcl` files (commit them) and prints the client IDs of two identities per environment: `<env>-infra` runs Terraform and `<env>-data` deploys the bundles.

### 2. Databricks account

Fill in `envs/global/account.tfvars` with your Entra groups and the client IDs above, then:

```bash
scripts/tf.sh global 10-account plan
scripts/tf.sh global 10-account apply
```

In the account console, give the **account admin** role to each `<env>-infra` service principal. It is needed to attach the private connectivity of serverless compute. If your organisation refuses, set `serverless_private_connectivity = { enabled = false }` and use classic compute only: the storage firewall blocks serverless without it.

### 3. Each environment

```bash
scripts/tf.sh dev 20-platform plan
scripts/tf.sh dev 20-platform apply
scripts/tf.sh dev 30-workspace plan
scripts/tf.sh dev 30-workspace apply
scripts/approve-serverless-endpoints.sh dev   # approve serverless access to the data lake
```

`apply` only runs the plan you just reviewed. The person or identity that runs `30-workspace` must be a workspace admin, which the creator of the workspace is.

### 4. CI/CD

1. In Azure DevOps, create one Azure Resource Manager service connection per environment, named `infra-<env>`: *App registration or managed identity (manual)*, *Workload identity federation*, with the client ID of `<env>-infra`.
2. Copy the issuer and subject it shows into `envs/global/bootstrap.tfvars`, then run `scripts/bootstrap.sh` again.
3. Create the Azure DevOps environments `infra-<env>`, with an approval on staging and prod.
4. Create the pipeline from `infrastructure/ci/azure-pipelines.infra.yml` and add it as a build validation policy on `main`.

Pull requests are checked and planned against dev. Merges to `main` go through the environments in order. A nightly run fails if someone changed a resource by hand. A pull request runs with the dev identity, so restrict who can open one.

### 5. Hand over to the data team

```bash
scripts/export-bundle-vars.sh dev ../databricks
```

This writes the storage account, catalog and warehouse IDs where the bundle reads them (`.databricks/bundle/<target>/variable-overrides.json`), and prints the workspace URL to put in the bundle. Choose the variables with `bundle_variables` in `workspace.tfvars`. The names must be declared in the bundle.

## Main choices

| Need | Setting | File |
|---|---|---|
| Outbound traffic through a hub firewall | `network.egress_mode = "firewall"`, `firewall_private_ip`, `hub_virtual_network_id` | platform |
| VNet supplied by the network team | `existing_network` | platform |
| Central private DNS zones | `existing_private_dns_zone_ids` | platform |
| Clusters reach Databricks privately | `workspace.private_link_enabled` | platform |
| No public access to the workspace | `workspace.public_network_access_enabled = false`, with a self-hosted CI agent in the network | platform |
| PCI DSS, HIPAA... profile | `workspace.compliance_security_profile_standards` (extra cost, removing one recreates the workspace) | platform |
| Secrets | `key_vault.integration`, see below | platform |
| Catalogs, schemas, volumes, grants | `catalogs`, `external_location_grants` | workspace |
| Cluster limits, SQL warehouses | `cluster_policies`, `sql_warehouses` | workspace |
| Allowed client IPs | `ip_access_list` (include the CI agents and yourself) | workspace |

**Secrets.** With `unity_catalog` (default), secrets stay in Key Vault and access is granted per schema. With `secret_scope`, clusters can use `{{secrets/scope/key}}` in Spark configuration, but Databricks only supports this on vaults using access policies, so the framework switches the vault model for you. Nobody reaches the vault from the internet: add secrets from the private network, or list your IP in `key_vault.allowed_ip_ranges`.

**Grants are authoritative.** Terraform removes any grant on these catalogs, schemas and locations that is not in the configuration.

## Protection against mistakes

- `tf.sh` refuses a plan that deletes or replaces storage, Key Vault, network, workspace, catalogs or schemas. Override with `ALLOW_DESTRUCTIVE=true` once you have read the plan.
- `destroy` is refused when `is_production = true`.
- Production storage, Key Vault and workspace carry a delete lock. To remove one on purpose, first apply `delete_locks_enabled = false`.
- Deleted files can be recovered for 14 days (`soft_delete_retention_days`). A longer time also delays the [erasure of a cardholder](../governance/erasure_procedure.md). ADLS Gen2 does not support blob versioning.

## Checks

```bash
scripts/test.sh   # format, validate, tests; no cloud access
```

The tests also run every `envs/*/` configuration against the stacks, so a bad value fails before it reaches Azure. The CI adds TFLint and Trivy. Accepted Trivy findings are explained in `.trivyignore`.

## Troubleshooting

| Symptom | Cause |
|---|---|
| Serverless query fails with a storage 403 | Endpoints not approved: run `approve-serverless-endpoints.sh`, then wait about 10 minutes |
| External location fails with a 403 on first apply | The role assignment is not effective yet: plan and apply again |
| `30-workspace` plan: unsupported attribute on `outputs` | `20-platform` is not applied yet in this environment |
| Secret scope creation fails | `key_vault.integration` is not `secret_scope`, or the caller is not Contributor on the vault |
| State is locked after a cancelled run | `scripts/tf.sh <env> <stack> force-unlock <id>` |

## Not included

- **Customer-managed encryption keys.** Data is encrypted with Microsoft-managed keys, twice on storage.
- **Firewall on the workspace's own storage account** (DBFS root). DBFS is disabled instead (`disable_legacy_features`).
- **Column masks and row filters.** They depend on tables, so they stay with the data code (`governance/grants.sql`).
- **Multi-region disaster recovery.** `GZRS` replicates the files, not the workspace.
- **A GitHub Actions workflow.** The scripts and the federated identities work with it, only the workflow is missing.
