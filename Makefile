.PHONY: help install lint format test test-unit test-integration test-dq \
        infra-test infra-init infra-plan infra-apply infra-destroy infra-export \
        bundle-validate bundle-deploy bundle-deploy-prod bundle-destroy \
        run-pipeline run-bronze run-silver run-gold \
        governance-setup governance-grants clean

SHELL := /bin/bash
ENV   ?= dev
# Same names as the targets of databricks/bundle.yml
CATALOG = $(if $(filter prod,$(ENV)),lakehouse_catalog,lakehouse_catalog_$(ENV))
PREFIX  = $(if $(filter prod,$(ENV)),main,$(ENV))
STACK ?= 20-platform

help:  ## Show this help message
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "\033[36m%-30s\033[0m %s\n", $$1, $$2}'

# ---------------------------------------------------------------------------
# Python setup
# ---------------------------------------------------------------------------
install:  ## Install all Python dependencies (including dev extras)
	pip install -e ".[dev]"

lint:  ## Run ruff linter
	ruff check databricks/src tests scripts

format:  ## Auto-fix linting issues
	ruff check --fix databricks/src tests scripts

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
infra-test:  ## Check the Terraform code offline (format, validate, tests)
	infrastructure/scripts/test.sh

infra-init:  ## Initialise a stack (STACK=20-platform|30-workspace)
	infrastructure/scripts/tf.sh $(ENV) $(STACK) init

infra-plan:  ## Plan a stack for the target environment
	infrastructure/scripts/tf.sh $(ENV) $(STACK) plan

infra-apply:  ## Apply the plan saved by infra-plan
	infrastructure/scripts/tf.sh $(ENV) $(STACK) apply

infra-destroy:  ## Destroy a stack (refused in production)
	infrastructure/scripts/tf.sh $(ENV) $(STACK) destroy

infra-export:  ## Hand the Terraform outputs to the Databricks bundle
	infrastructure/scripts/export-bundle-vars.sh $(ENV) databricks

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
	python scripts/apply_sql.py governance/unity_catalog_setup.sql --catalog $(CATALOG) --prefix $(PREFIX)

governance-grants:  ## Apply RBAC grants SQL
	python scripts/apply_sql.py governance/grants.sql --catalog $(CATALOG) --prefix $(PREFIX)

# ---------------------------------------------------------------------------
# Azure DevOps helpers
# ---------------------------------------------------------------------------
devops-trigger:  ## Trigger the Azure DevOps pipeline via az CLI (requires az login)
	az pipelines run --name "azure-lakehouse-platform" --branch main

erasure-check:  ## Count the rows of one cardholder and list the source files (REQUEST=REQ-1)
	python scripts/erase_cardholder.py --catalog $(CATALOG) --prefix $(PREFIX) --request-id $(REQUEST)

erasure-run:  ## Delete one cardholder from Bronze and Silver (REQUEST=REQ-1)
	python scripts/erase_cardholder.py --catalog $(CATALOG) --prefix $(PREFIX) --request-id $(REQUEST) --execute

erasure-verify:  ## Check that nothing is left after the Gold refresh (REQUEST=REQ-1)
	python scripts/erase_cardholder.py --catalog $(CATALOG) --prefix $(PREFIX) --request-id $(REQUEST) --verify

# ---------------------------------------------------------------------------
# Clean
# ---------------------------------------------------------------------------
clean:  ## Remove Python build artefacts and test cache
	find . -type d -name "__pycache__" -exec rm -rf {} + 2>/dev/null || true
	find . -type d -name ".pytest_cache" -exec rm -rf {} + 2>/dev/null || true
	find . -type d -name "*.egg-info" -exec rm -rf {} + 2>/dev/null || true
	find . -name "*.pyc" -delete 2>/dev/null || true
