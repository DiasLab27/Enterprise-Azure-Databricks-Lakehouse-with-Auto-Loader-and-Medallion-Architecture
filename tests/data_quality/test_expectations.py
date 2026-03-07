"""
Data Quality tests – validate DLT Expectation outputs after a pipeline run.

Queries the DLT event log via Databricks SDK to assert pass/fail rates.
Run after a pipeline execution in any target environment.

Pre-requisites:
  DATABRICKS_HOST and DATABRICKS_TOKEN environment variables set.
"""
import os
import pytest

try:
    from databricks.sdk import WorkspaceClient

    SDK_AVAILABLE = True
except ImportError:
    SDK_AVAILABLE = False

MAX_FAILURE_RATE = 0.01
CRITICAL_EXPECTATIONS = {"valid_transaction_id", "valid_customer_id"}


@pytest.fixture(scope="session")
def w():
    if not SDK_AVAILABLE:
        pytest.skip("databricks-sdk not installed")
    host = os.environ.get("DATABRICKS_HOST")
    token = os.environ.get("DATABRICKS_TOKEN")
    if not host or not token:
        pytest.skip("DATABRICKS_HOST / DATABRICKS_TOKEN not set")
    return WorkspaceClient(host=host, token=token)


@pytest.fixture(scope="session")
def bronze_pipeline_id(w):
    for p in w.pipelines.list_pipelines():
        if "bronze" in p.name.lower():
            return p.pipeline_id
    pytest.skip("Bronze pipeline not found in workspace")


@pytest.fixture(scope="session")
def dq_events(w, bronze_pipeline_id):
    events = w.pipelines.list_pipeline_events(pipeline_id=bronze_pipeline_id)
    return [
        e for e in events
        if e.event_type == "flow_progress"
        and e.details
        and hasattr(e.details, "flow_progress")
        and e.details.flow_progress
        and e.details.flow_progress.data_quality
    ]


class TestBronzeAutoLoaderDataQuality:
    def test_dq_events_exist(self, dq_events):
        assert len(dq_events) > 0, "No DQ events found – pipeline may not have run yet"

    def test_critical_expectations_zero_failures(self, dq_events):
        for event in dq_events:
            dq = event.details.flow_progress.data_quality
            if not dq or not dq.expectations:
                continue
            for exp in dq.expectations:
                if exp.name in CRITICAL_EXPECTATIONS:
                    assert exp.failed_count == 0, (
                        f"CRITICAL expectation '{exp.name}' had {exp.failed_count} failures"
                    )

    def test_non_critical_failure_rate_within_threshold(self, dq_events):
        for event in dq_events:
            dq = event.details.flow_progress.data_quality
            if not dq or not dq.expectations:
                continue
            for exp in dq.expectations:
                if exp.name in CRITICAL_EXPECTATIONS:
                    continue
                total = (exp.passed_count or 0) + (exp.failed_count or 0)
                if total == 0:
                    continue
                rate = exp.failed_count / total
                assert rate <= MAX_FAILURE_RATE, (
                    f"Expectation '{exp.name}' failure rate {rate:.2%} exceeds {MAX_FAILURE_RATE:.2%}"
                )

    def test_autoloader_rescued_data_acceptable(self, dq_events):
        """
        Auto Loader places schema-incompatible fields in _rescued_data.
        This test ensures the rescued column isn't growing beyond an acceptable threshold.
        """
        # This test is informational – set to a warning threshold of 5 %
        RESCUED_THRESHOLD = 0.05
        for event in dq_events:
            dq = event.details.flow_progress.data_quality
            if not dq or not dq.expectations:
                continue
            for exp in dq.expectations:
                if "rescued" in exp.name.lower():
                    total = (exp.passed_count or 0) + (exp.failed_count or 0)
                    if total == 0:
                        continue
                    rate = exp.failed_count / total
                    assert rate <= RESCUED_THRESHOLD, (
                        f"Auto Loader rescued data rate {rate:.2%} exceeds {RESCUED_THRESHOLD:.2%} – "
                        "schema evolution may be required"
                    )
