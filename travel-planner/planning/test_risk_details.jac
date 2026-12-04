"""Risk panel facts: severity, rule, affected items, likelihood and evidence state."""
import os;
import tempfile;
import from unittest.mock { patch }
import server.main as api;
import from planning.risk_details { riskFacts, evidenceState }
import from tests.workspace_fixture { TEST_WORKSPACE }

test "analyzer risks show severity, rule, affected items, likelihood and source freshness" {
    risk = {"rule_id": "weather_exposure", "severity": "high", "node_ids": ["a", "gone"], "probability_pct": 90,
        "status": "flagged", "sources": [{"id": "s1", "current": True}, {"id": "s2", "current": False}]};
    rows = {row[0]: row[1] for row in riskFacts(risk, {"a": "Outdoor garden visit"})};
    assert rows == {"Severity": "High", "Rule": "Weather exposure (weather_exposure)",
        "Affected items": "Outdoor garden visit, Removed itinerary item", "Likelihood": "90%",
        "Evidence": "1 of 2 sources need refreshing"};
    assert [row[0] for row in riskFacts(risk, {})] == ["Severity", "Rule", "Affected items", "Likelihood", "Evidence"];
}

test "missing values stay visible instead of being guessed" {
    rows = {row[0]: row[1] for row in riskFacts({"status": "unresolved"}, {})};
    assert rows == {"Severity": "Not rated", "Rule": "Not recorded", "Affected items": "None recorded",
        "Evidence": "Missing: no supporting source is recorded"};
    assert "Likelihood" not in rows;
    assert riskFacts({"rule_id": "new_rule"}, {})[1][1] == "new rule (new_rule)";
    assert evidenceState({"sources": [{"current": True}]}) == "Source is current";
    assert evidenceState({"sources": [{"current": True}, {"current": True}]}) == "All 2 sources are current";
}

test "traveler reports describe their own freshness" {
    assert evidenceState({"source": "traveler_report", "status": "flagged"}) == "Reported by you, still current";
    expired = {"source": "user://trip/t/reported-change", "checked_at": "2026-12-01T09:00:00+00:00", "expires_at": "2026-12-01T09:15:00+00:00"};
    assert evidenceState({"source": "traveler_report", "status": "unresolved", "evidence": expired}) == "Your report has expired; report it again";
    assert evidenceState({"source": "traveler_report", "status": "unresolved"}) == "Missing: your report has no source or check time recorded";
    assert evidenceState({"source": "traveler_report", "status": "unresolved", "evidence": {"source": "user://x"}}) == "Missing: your report has no source or check time recorded";
}

test "every risk in the demo trips produces complete panel facts with real item titles" {
    with tempfile.TemporaryDirectory() as directory, patch.dict(os.environ, {"TRAVEL_DB_PATH": directory + "/trip.db"}) {
        for scenario in ["rain", "arrival_delay"] {
            trip_id = api.create_planning_demo(TEST_WORKSPACE, scenario)["trip_id"];
            state = api.planning_state(TEST_WORKSPACE, trip_id);
            titles = {item["id"]: item["title"] for item in state["items"]};
            assert state["risks"], scenario;
            for risk in state["risks"] {
                rows = {row[0]: row[1] for row in riskFacts(risk, titles)};
                assert rows["Severity"] in ("High", "Medium", "Low"), (scenario, risk["id"]);
                assert rows["Rule"].endswith("(" + risk["rule_id"] + ")");
                assert "Removed itinerary item" not in rows["Affected items"] and rows["Affected items"] != "None recorded";
            }
        }
    }
}
