.PHONY: help install lint format test test-unit test-integration test-dq \
        infra-init infra-plan infra-apply infra-destroy \
        bundle-validate bundle-deploy bundle-deploy-prod bundle-destroy \
        run-pipeline run-bronze run-silver run-gold \
        governance-setup governance-grants clean

SHELL := /bin/bash
ENV   ?= dev

help:  ## Show this help message
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "\033[36m%-30s\033[0m %s\n", $$1, $$2}'

# ---------------------------------------------------------------------------
# Python setup
# ---------------------------------------------------------------------------
install:  ## Install all Python dependencies (including dev extras)
	pip install -e ".[dev]"

lint:  ## Run ruff linter and formatter check
	ruff check databricks/src tests
	ruff format --check databricks/src tests

format:  ## Auto-fix linting issues and format code
	ruff check --fix databricks/src tests
	ruff format databricks/src tests

# ---------------------------------------------------------------------------
# Tests
# ---------------------------------------------------------------------------
test: test-unit  ## Run all tests

test-unit:  ## Run unit tests locally with PySpark (no Azure/Databricks connection)
	pytest tests/unit -v --cov=databricks/src --cov-report=term-missing

test-integration:  ## Run integration tests against live Azure Databricks workspace
	pytest tests/integration -v --timeout=600

test-dq:  ## Run Data Quality expectation tests against pipeline event logs
	pytest tests/data_quality -v

# ---------------------------------------------------------------------------
# Terraform – Azure Infrastructure
# ---------------------------------------------------------------------------
infra-init:  ## Initialise Terraform for the target environment
	cd infrastructure/envs/$(ENV) && terraform init

infra-plan:  ## Show Terraform plan for the target environment
	cd infrastructure/envs/$(ENV) && terraform plan -var-file=terraform.tfvars

infra-apply:  ## Apply Terraform changes for the target environment
	cd infrastructure/envs/$(ENV) && terraform apply -var-file=terraform.tfvars

infra-destroy:  ## Destroy all Azure resources for the target environment (USE WITH CAUTION)
	cd infrastructure/envs/$(ENV) && terraform destroy -var-file=terraform.tfvars

# ---------------------------------------------------------------------------
# Databricks Asset Bundles
# ---------------------------------------------------------------------------
bundle-validate:  ## Validate the DABs bundle configuration
	cd databricks && databricks bundle validate -t $(ENV)

bundle-deploy:  ## Deploy DABs bundle to the target environment (default: dev)
	cd databricks && databricks bundle deploy -t $(ENV)

bundle-deploy-prod:  ## Deploy to production (requires manual confirmation)
	@read -p "Deploy to PRODUCTION? [yes/no]: " CONFIRM && \
	[ "$$CONFIRM" = "yes" ] && cd databricks && databricks bundle deploy -t prod || echo "Cancelled."

bundle-destroy:  ## Destroy the DABs bundle in the target environment
	cd databricks && databricks bundle destroy -t $(ENV)

# ---------------------------------------------------------------------------
# Pipeline execution
# ---------------------------------------------------------------------------
run-pipeline:  ## Trigger the full Bronze → Silver → Gold orchestration workflow
	cd databricks && databricks bundle run main_lakehouse_workflow -t $(ENV)

run-bronze:  ## Trigger only the Bronze Auto Loader pipeline
	cd databricks && databricks bundle run bronze_pipeline -t $(ENV)

run-silver:  ## Trigger only the Silver transformation pipeline
	cd databricks && databricks bundle run silver_pipeline -t $(ENV)

run-gold:  ## Trigger only the Gold aggregation pipeline
	cd databricks && databricks bundle run gold_pipeline -t $(ENV)

# ---------------------------------------------------------------------------
# Governance
# ---------------------------------------------------------------------------
governance-setup:  ## Apply Unity Catalog setup SQL
	databricks sql execute --file governance/unity_catalog_setup.sql

governance-grants:  ## Apply RBAC grants SQL
	databricks sql execute --file governance/grants.sql

# ---------------------------------------------------------------------------
# Azure DevOps helpers
# ---------------------------------------------------------------------------
devops-trigger:  ## Trigger the Azure DevOps pipeline via az CLI (requires az login)
	az pipelines run --name "azure-lakehouse-platform" --branch main

# ---------------------------------------------------------------------------
# Clean
# ---------------------------------------------------------------------------
clean:  ## Remove Python build artefacts and test cache
	find . -type d -name "__pycache__" -exec rm -rf {} + 2>/dev/null || true
	find . -type d -name ".pytest_cache" -exec rm -rf {} + 2>/dev/null || true
	find . -type d -name "*.egg-info" -exec rm -rf {} + 2>/dev/null || true
	find . -name "*.pyc" -delete 2>/dev/null || true
