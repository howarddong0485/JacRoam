"""Travel endpoint tests use isolated temporary databases, never saved trip data."""
import server.main as service;
import from backup.history { append_snapshot, clock, identifier }
import json;
import uuid;
import from tests.workspace_fixture { TEST_WORKSPACE }
import os;
import unittest;
import tempfile;
import sqlite3;
import from jaclang.testing.testing { JacTestClient }
import replan.agent as replan_agent;
import from jaclang.byllm.lib { MockLLM }
import from replan.agent { ReplanSelection }

glob SERVER: str = os.path.join(os.path.dirname(__file__), "main.jac");

test "trip lifecycle, editing, exact currency amounts, state and cascade deletion" {
    with tempfile.TemporaryDirectory() as directory {
        os.environ["TRAVEL_DB_PATH"] = os.path.join(directory, "travel.sqlite3");
        client = JacTestClient.from_file(SERVER, base_path=os.path.join(directory, "store"));
        try {
            trip = client.post("/function/save_trip", json={"workspace_key":TEST_WORKSPACE, "title": "Kyoto week", "destination": "Kyoto, Japan", "start_date": "2026-11-01", "end_date": "2026-11-07", "budget": "2500.10"}).data["result"];
            assert trip["budget_cents"] == 250010;
            booking = client.post("/function/save_item", json={"workspace_key":TEST_WORKSPACE, "trip_id": trip["id"], "title": "Hotel", "category": "stay", "date": "2026-11-01", "reference": "ABC123", "cost": "900.99"}).data["result"];
            assert booking["cost_cents"] == 90099;
            updated = client.post("/function/set_item_state", json={"workspace_key":TEST_WORKSPACE, "trip_id": trip["id"], "item_id": booking["id"], "done": True, "paid": True}).data["result"];
            assert updated["done"] and updated["paid"];
            edited = client.post("/function/save_item", json={"workspace_key":TEST_WORKSPACE, "trip_id": trip["id"], "item_id": booking["id"], "title": "Hotel, updated", "category": "stay", "date": "2026-11-02", "cost": "950.50"}).data["result"];
            assert edited["id"] == booking["id"] and edited["cost_cents"] == 95050;
            assert edited["done"] and edited["paid"];
            cleared = client.post("/function/save_item", json={"workspace_key":TEST_WORKSPACE, "trip_id": trip["id"], "item_id": booking["id"], "title": "Hotel, free", "category": "stay", "cost": "0"}).data["result"];
            assert cleared["paid"] is False;
            packed = client.post("/function/save_item", json={"workspace_key":TEST_WORKSPACE, "trip_id": trip["id"], "title": "Passport", "category": "packing"}).data["result"];
            assert packed["cost_cents"] == 0;
            assert client.post("/function/delete_item", json={"workspace_key":TEST_WORKSPACE, "trip_id": trip["id"], "item_id": packed["id"]}).data["result"] is True;
            assert client.post("/function/delete_item", json={"workspace_key":TEST_WORKSPACE, "trip_id": trip["id"], "item_id": packed["id"]}).data["result"] is False;
            assert client.post("/function/delete_trip", json={"workspace_key":TEST_WORKSPACE, "trip_id": trip["id"]}).data["result"] is True;
            assert client.post("/function/list_trips", json={"workspace_key":TEST_WORKSPACE}).data["result"] == [];
            conn = sqlite3.connect(os.environ["TRAVEL_DB_PATH"]);
            try { assert conn.execute("SELECT count(*) FROM items").fetchone()[0] == 0; }
            finally { conn.close(); }
        } finally { client.close(); }
    }
}

test "validation rejects invalid dates amounts trip bounds and foreign item IDs" {
    with tempfile.TemporaryDirectory() as directory {
        os.environ["TRAVEL_DB_PATH"] = os.path.join(directory, "travel.sqlite3");
        client = JacTestClient.from_file(SERVER, base_path=os.path.join(directory, "store"));
        try {
            base = {"title": "Autumn trip", "destination": "Boston", "start_date": "2026-10-10", "end_date": "2026-10-15"};
            for invalid in [
                {"title": " "}, {"start_date": "2026-02-30"}, {"end_date": "2026-10-01"},
                {"budget": "-1"}, {"budget": "1.234"}, {"budget": "NaN"}, {"currency": "XYZ"}
            ] {
                body = base.copy(); body.update(invalid);
                response = client.post("/function/save_trip", json={"workspace_key":TEST_WORKSPACE, **body});
                assert not response.ok, str(body);
            }
            trip = client.post("/function/save_trip", json={"workspace_key":TEST_WORKSPACE, **base}).data["result"];
            second = client.post("/function/save_trip", json={"workspace_key":TEST_WORKSPACE, **base}).data["result"];
            for invalid_item in [
                {"date": "2026-10-16"}, {"date": "2026-10-09"}, {"time": "09:00"},
                {"date": "2026-10-10", "time": "24:00"}, {"cost": "-1"},
                {"category": "packing", "cost": "10"}, {"category": "packing", "date": "2026-10-10"},
                {"category": "unknown"}, {"title": " "}, {"trip_id": "missing"}
            ] {
                body = {"trip_id": trip["id"], "title": "An item"}; body.update(invalid_item);
                assert not client.post("/function/save_item", json={"workspace_key":TEST_WORKSPACE, **body}).ok, str(body);
            }
            item = client.post("/function/save_item", json={"workspace_key":TEST_WORKSPACE, "trip_id": trip["id"], "title": "Museum", "date": "2026-10-14", "cost": "0.10"}).data["result"];
            assert not client.post("/function/set_item_state", json={"workspace_key":TEST_WORKSPACE, "trip_id": second["id"], "item_id": item["id"], "done": True, "paid": True}).ok;
            assert not client.post("/function/save_item", json={"workspace_key":TEST_WORKSPACE, "trip_id": second["id"], "item_id": item["id"], "title": "Moved"}).ok;
            edit_trip = base.copy(); edit_trip.update({"trip_id": trip["id"], "end_date": "2026-10-12"});
            assert not client.post("/function/save_trip", json={"workspace_key":TEST_WORKSPACE, **edit_trip}).ok;
            edit_trip["end_date"] = "2026-10-15"; edit_trip["currency"] = "EUR";
            assert not client.post("/function/save_trip", json={"workspace_key":TEST_WORKSPACE, **edit_trip}).ok;
            assert client.post("/function/delete_item", json={"workspace_key":TEST_WORKSPACE, "trip_id": second["id"], "item_id": item["id"]}).data["result"] is False;
            assert len(client.post("/function/list_items", json={"workspace_key":TEST_WORKSPACE, "trip_id": trip["id"]}).data["result"]) == 1;
        } finally { client.close(); }
    }
}

test "independent server sessions preserve data and itinerary ordering" {
    with tempfile.TemporaryDirectory() as directory {
        os.environ["TRAVEL_DB_PATH"] = os.path.join(directory, "travel.sqlite3");
        first = JacTestClient.from_file(SERVER, base_path=os.path.join(directory, "first"));
        try {
            trip = first.post("/function/save_trip", json={"workspace_key":TEST_WORKSPACE, "title": "Weekend", "destination": "Chicago", "start_date": "2026-12-01", "end_date": "2026-12-03", "notes": "Remember the train tickets"}).data["result"];
            for (title, date, time) in [("Undated idea", "", ""), ("Flexible", "2026-12-02", ""), ("Morning", "2026-12-02", "09:00"), ("Earlier", "2026-12-01", "18:00")] {
                first.post("/function/save_item", json={"workspace_key":TEST_WORKSPACE, "trip_id": trip["id"], "title": title, "date": date, "time": time});
            }
        } finally { first.close(); }
        second = JacTestClient.from_file(SERVER, base_path=os.path.join(directory, "second"));
        try {
            assert second.post("/function/list_trips", json={"workspace_key":TEST_WORKSPACE}).data["result"][0]["notes"] == "Remember the train tickets";
            items = second.post("/function/list_items", json={"workspace_key":TEST_WORKSPACE, "trip_id": trip["id"]}).data["result"];
            assert [item["title"] for item in items] == ["Earlier", "Morning", "Flexible", "Undated idea"];
        } finally { second.close(); }
    }
}

# Direct service tests use temporary SQLite databases and no external providers.

# These exercise the same public functions used by the web app, without HTTP auth storage.
test "sample demos start in the future and show sample names instead of placeholders" {
    with tempfile.TemporaryDirectory() as directory {
        os.environ["TRAVEL_DB_PATH"] = os.path.join(directory, "travel.sqlite3");
        today = clock().date().isoformat();
        trip = service.replan_demo(TEST_WORKSPACE)["trip_id"];
        state = service.replan_state(TEST_WORKSPACE, trip);
        assert all(item["date"] > today for item in state["items"]), "the flight-delay demo must be an upcoming trip";
        flight = [i for i in state["items"] if i["title"] == "Flight arrival"][0];
        rules = [i for i in state["items"] if i["latest_start"]];
        assert rules and all(i["latest_start"][:10] >= i["date"] for i in rules), "latest starts move with their items";
        result = service.propose_replan(TEST_WORKSPACE, trip, flight["id"], "delayed", 180);
        shown = [c["after"]["title"] for p in result["proposals"] for c in p["changes"]] + [i["location"] + " " + i["notes"] for i in state["items"]];
        assert result["proposals"] and not any("Mock" in text or "Synthetic" in text or "fixture:" in text for text in shown), str(shown);
        assert "Takeaway dinner" in shown;
        rain = service.create_planning_demo(TEST_WORKSPACE, "rain")["trip_id"];
        assert not any("Synthetic" in item["notes"] for item in service.replan_state(TEST_WORKSPACE, rain)["items"]);
    }
}

test "sample map stops have real coordinates so they appear without a lookup" {
    with tempfile.TemporaryDirectory() as directory {
        os.environ["TRAVEL_DB_PATH"] = os.path.join(directory, "travel.sqlite3");
        trip = service.create_planning_demo(TEST_WORKSPACE, "map")["trip_id"];
        state = service.load_trip_map(TEST_WORKSPACE, trip);
        titles = {item.title: item.id for item in service.list_items(TEST_WORKSPACE, trip)};
        for title in ["Outdoor garden visit", "Original dinner", "Evening hotel check-in"] {
            pin = state["pins"][titles[title]];
            assert 42.3 < pin["lat"] < 42.4 and -71.1 < pin["lon"] < -71.0, title;
        }
    }
}

test "trip overview alerts list the sample risks with their items and evidence" {
    with tempfile.TemporaryDirectory() as directory {
        os.environ["TRAVEL_DB_PATH"] = os.path.join(directory, "travel.sqlite3");
        rain = service.create_planning_demo(TEST_WORKSPACE, "rain")["trip_id"];
        alerts = service.trip_alerts(TEST_WORKSPACE, rain);
        assert alerts and alerts[0]["status"] == "flagged" and "rain" in alerts[0]["summary"];
        assert alerts[0]["items"] == "Outdoor garden visit" and alerts[0]["when"].endswith("· 11:00");
        assert alerts[0]["signature"].startswith(alerts[0]["id"] + "|") and alerts[0]["facts"];
        map_trip = service.create_planning_demo(TEST_WORKSPACE, "map")["trip_id"];
        assert len(service.trip_alerts(TEST_WORKSPACE, map_trip)) == 2;
        flight = service.replan_demo(TEST_WORKSPACE)["trip_id"];
        assert all(alert["summary"] and alert["signature"] for alert in service.trip_alerts(TEST_WORKSPACE, flight));
    }
}

test "delay combines backups and acceptance preserves fixed items and boundaries" {
    with tempfile.TemporaryDirectory() as directory {
        os.environ["TRAVEL_DB_PATH"] = os.path.join(directory, "travel.sqlite3");
        trip = service.replan_demo(TEST_WORKSPACE)["trip_id"];
        before = service.replan_state(TEST_WORKSPACE, trip);
        disrupted = [i for i in before["items"] if i["title"] == "Flight arrival"][0];
        fixed = [i for i in before["items"] if i["fixed"]][0];
        result = service.propose_replan(TEST_WORKSPACE, trip, disrupted["id"], "delayed", 180);
        assert len(result["proposals"]) == 3;
        assert service.replan_state(TEST_WORKSPACE, trip)["version"] == before["version"];
        assert service.replan_state(TEST_WORKSPACE, trip)["items"] == before["items"];
        first = result["proposals"][0];
        assert len([c for c in first["changes"] if c["backup_id"]]) == 2;
        assert fixed["id"] not in [c["item_id"] for c in first["changes"]];
        assert service.review_replan(TEST_WORKSPACE, trip, first["id"], True)["status"] == "accepted";
        after = service.replan_state(TEST_WORKSPACE, trip);
        assert after["version"] > before["version"];
        assert [i for i in after["items"] if i["id"] == fixed["id"]][0] == fixed;
        assert sum([i["cost_cents"] for i in after["items"]]) == first["projected_total_cents"];
        caught = False;
        try { service.review_replan(TEST_WORKSPACE, trip, first["id"], True); } except ValueError { caught = True; }
        assert caught;
    }
}

test "reject and manual combination never mutate the active itinerary until acceptance" {
    with tempfile.TemporaryDirectory() as directory {
        os.environ["TRAVEL_DB_PATH"] = os.path.join(directory, "travel.sqlite3");
        trip = service.replan_demo(TEST_WORKSPACE)["trip_id"]; before = service.replan_state(TEST_WORKSPACE, trip);
        disrupted = [i for i in before["items"] if i["category"] == "food"][0];
        result = service.propose_replan(TEST_WORKSPACE, trip, disrupted["id"], "interrupted");
        assert len(result["proposals"]) == 3;
        assert service.review_replan(TEST_WORKSPACE, trip, result["proposals"][0]["id"], False)["status"] == "rejected";
        assert service.replan_state(TEST_WORKSPACE, trip)["items"] == before["items"];
        selected = result["backups"][0];
        custom = service.combine_replan(TEST_WORKSPACE, trip, result["event_id"], {disrupted["id"]: selected["id"]});
        assert custom["mode"] == "custom";
        assert custom["proposals"][0]["changes"][0]["backup_id"] == selected["id"];
        assert service.replan_state(TEST_WORKSPACE, trip)["version"] == before["version"];
        caught = False;
        try { service.combine_replan(TEST_WORKSPACE, trip, result["event_id"], {disrupted["id"]: "invented-backup"}); } except ValueError { caught = True; }
        assert caught;
        assert service.review_replan(TEST_WORKSPACE, trip, custom["proposals"][0]["id"], True)["status"] == "accepted";
    }
}

test "manual edits invalidate patches and duplicate event IDs cannot apply twice" {
    with tempfile.TemporaryDirectory() as directory {
        os.environ["TRAVEL_DB_PATH"] = os.path.join(directory, "travel.sqlite3");
        trip = service.replan_demo(TEST_WORKSPACE)["trip_id"]; state = service.replan_state(TEST_WORKSPACE, trip);
        disrupted = [i for i in state["items"] if i["title"] == "Flight arrival"][0];
        old = service.propose_replan(TEST_WORKSPACE, trip, disrupted["id"], "delayed", 180, "event-one");
        service.set_item_state(TEST_WORKSPACE, trip, disrupted["id"], False, True);
        caught = False;
        try { service.review_replan(TEST_WORKSPACE, trip, old["proposals"][0]["id"], True); } except ValueError { caught = True; }
        assert caught;
        fresh = service.propose_replan(TEST_WORKSPACE, trip, disrupted["id"], "delayed", 180, "event-one");
        assert fresh["event_id"] == old["event_id"];
        assert service.review_replan(TEST_WORKSPACE, trip, fresh["proposals"][0]["id"], True)["status"] == "accepted";
        caught = False;
        try { service.propose_replan(TEST_WORKSPACE, trip, disrupted["id"], "delayed", 180, "event-one"); } except ValueError { caught = True; }
        assert caught;
    }
}

test "fixed conflicts, cycles, invalid inputs and unknown timestamps are rejected" {
    with tempfile.TemporaryDirectory() as directory {
        os.environ["TRAVEL_DB_PATH"] = os.path.join(directory, "travel.sqlite3");
        trip = service.replan_demo(TEST_WORKSPACE)["trip_id"]; state = service.replan_state(TEST_WORKSPACE, trip);
        disrupted = [i for i in state["items"] if i["title"] == "Flight arrival"][0];
        car = [i for i in state["items"] if i["title"] == "Rental-car pickup"][0];
        service.replan_save_rules(TEST_WORKSPACE, trip, car["id"], 30, car["date"] + "T17:00", True);
        conflict = service.propose_replan(TEST_WORKSPACE, trip, disrupted["id"], "delayed", 180);
        assert conflict["proposals"] == [];
        assert "is fixed or completed" in conflict["warnings"][0];
        caught = False;
        try { service.replan_save_dependency(TEST_WORKSPACE, trip, car["id"], disrupted["id"], 0); } except ValueError { caught = True; }
        assert caught;
        assert len(service.replan_state(TEST_WORKSPACE, trip)["dependencies"]) == 4;
        undated = service.save_item(TEST_WORKSPACE, trip, "Unscheduled idea");
        caught = False;
        try { service.propose_replan(TEST_WORKSPACE, trip, undated.id, "delayed", 10); } except ValueError { caught = True; }
        assert caught;
        caught = False;
        try { service.propose_replan(TEST_WORKSPACE, trip, disrupted["id"], "delayed", -10); } except ValueError { caught = True; }
        assert caught;
    }
}

test "paid interrupted items retain prior payments and do not invent refunds" {
    with tempfile.TemporaryDirectory() as directory {
        os.environ["TRAVEL_DB_PATH"] = os.path.join(directory, "travel.sqlite3");
        trip = service.replan_demo(TEST_WORKSPACE)["trip_id"]; state = service.replan_state(TEST_WORKSPACE, trip);
        dinner = [i for i in state["items"] if i["category"] == "food"][0];
        service.set_item_state(TEST_WORKSPACE, trip, dinner["id"], False, True);
        result = service.propose_replan(TEST_WORKSPACE, trip, dinner["id"], "interrupted");
        proposal = result["proposals"][0];
        assert proposal["retained_paid_cents"] == dinner["cost_cents"];
        service.review_replan(TEST_WORKSPACE, trip, proposal["id"], True);
        after = service.replan_state(TEST_WORKSPACE, trip);
        expenses = [i for i in after["items"] if i["category"] == "expense"];
        assert len(expenses) == 1 and expenses[0]["paid"];
        assert sum([i["cost_cents"] for i in after["items"]]) == proposal["projected_total_cents"];
        assert not [i for i in after["items"] if i["id"] == dinner["id"]][0]["paid"];
    }
}

test "Jac by llm selects supplied combinations and rejects hallucinated IDs" {
    with tempfile.TemporaryDirectory() as directory {
        os.environ["TRAVEL_DB_PATH"] = os.path.join(directory, "travel.sqlite3");
        trip = service.replan_demo(TEST_WORKSPACE)["trip_id"];
        dinner = [i for i in service.replan_state(TEST_WORKSPACE, trip)["items"] if i["category"] == "food"][0];
        original_model = replan_agent.replan_model;
        try {
            replan_agent.replan_model = MockLLM(outputs=[ReplanSelection(combination_ids=["combination-1", "combination-3"], explanation="Two supplied mock backup combinations.")]);
            result = service.propose_replan(TEST_WORKSPACE, trip, dinner["id"], "interrupted", use_llm=True);
            assert result["mode"] == "llm", str(result["warnings"]);
            assert len(result["proposals"]) == 2;
            replan_agent.replan_model = MockLLM(outputs=[ReplanSelection(combination_ids=["invented"], explanation="Unsupported")]);
            fallback = service.propose_replan(TEST_WORKSPACE, trip, dinner["id"], "interrupted", use_llm=True);
            assert fallback["mode"] == "mock";
            assert "LLM selection unavailable or invalid" in fallback["warnings"][-1];
        } finally { replan_agent.replan_model = original_model; }
    }
}

test "budget violations and independent fixed timing boundaries block repairs" {
    with tempfile.TemporaryDirectory() as directory {
        os.environ["TRAVEL_DB_PATH"] = os.path.join(directory, "travel.sqlite3");
        trip = service.replan_demo(TEST_WORKSPACE)["trip_id"]; state = service.replan_state(TEST_WORKSPACE, trip);
        dinner = [i for i in state["items"] if i["category"] == "food"][0];
        conn = service._connect();
        try { conn.execute("UPDATE trips SET budget_cents=1 WHERE id=?", (trip,)); conn.commit(); }
        finally { conn.close(); }
        impossible = service.propose_replan(TEST_WORKSPACE, trip, dinner["id"], "interrupted");
        assert impossible["proposals"] == [];
        assert "This plan goes over the trip budget" in impossible["warnings"];
        conn = service._connect();
        try { conn.execute("UPDATE trips SET budget_cents=150000 WHERE id=?", (trip,)); conn.commit(); }
        finally { conn.close(); }
        # This item has no dependency edge: full-trip validation must still catch the overlap.
        flight = [i for i in state["items"] if i["title"] == "Flight arrival"][0];
        boundary = service.save_item(TEST_WORKSPACE, trip, "Independent fixed show", "activity", flight["date"], "20:00");
        service.replan_save_rules(TEST_WORKSPACE, trip, boundary.id, 60, flight["date"] + "T20:00", True);
        revised = service.propose_replan(TEST_WORKSPACE, trip, flight["id"], "delayed", 180);
        for proposal in revised["proposals"] {
            assert boundary.id not in [c["item_id"] for c in proposal["changes"]];
        }
        assert any(["would overlap" in warning for warning in revised["warnings"]]);
    }
}

test "failed application rolls back changes retained payments and event status" {
    with tempfile.TemporaryDirectory() as directory {
        os.environ["TRAVEL_DB_PATH"] = os.path.join(directory, "travel.sqlite3");
        trip = service.replan_demo(TEST_WORKSPACE)["trip_id"];
        dinner = [i for i in service.replan_state(TEST_WORKSPACE, trip)["items"] if i["category"] == "food"][0];
        service.set_item_state(TEST_WORKSPACE, trip, dinner["id"], False, True);
        before = service.replan_state(TEST_WORKSPACE, trip);
        proposal = service.propose_replan(TEST_WORKSPACE, trip, dinner["id"], "interrupted")["proposals"][0];
        conn = service._connect();
        try {
            conn.execute("CREATE TRIGGER fail_simulated_write BEFORE UPDATE ON items BEGIN SELECT RAISE(ABORT, 'test failure'); END");
            conn.commit();
        } finally { conn.close(); }
        caught = False;
        try { service.review_replan(TEST_WORKSPACE, trip, proposal["id"], True); } except sqlite3.IntegrityError { caught = True; }
        assert caught;
        assert service.replan_state(TEST_WORKSPACE, trip)["items"] == before["items"];
        assert service.replan_state(TEST_WORKSPACE, trip)["version"] == before["version"];
        conn = service._connect();
        try { conn.execute("DROP TRIGGER fail_simulated_write"); conn.commit(); }
        finally { conn.close(); }
        assert service.review_replan(TEST_WORKSPACE, trip, proposal["id"], True)["status"] == "accepted";
    }
}

test "guided demo supports both backup scenarios and saved dependency-aware replanning" {
    with tempfile.TemporaryDirectory() as directory {
        os.environ["TRAVEL_DB_PATH"] = os.path.join(directory, "travel.sqlite3");
        trip = service.replan_demo(TEST_WORKSPACE)["trip_id"];
        before = service.replan_state(TEST_WORKSPACE, trip);
        assert before["trip"]["destination"] == "Boston";
        dinner = [i for i in before["items"] if i["category"] == "food"][0];
        walk = [i for i in before["items"] if i["title"] == "Outdoor harbor walk"][0];
        flight = [i for i in before["items"] if i["title"] == "Flight arrival"][0];
        for (item, scenario) in [(dinner, "arrival_delay"), (walk, "rain")] {
            preview = service.preview_backups(TEST_WORKSPACE, trip, item["id"], scenario);
            assert len(preview.options) == 2;
            assert preview.status == "needs_validation";
        }
        assert service.replan_state(TEST_WORKSPACE, trip)["version"] == before["version"];
        plans = service.propose_replan(TEST_WORKSPACE, trip, flight["id"], "delayed", 180)["proposals"];
        assert len(plans) == 3;
        assert service.replan_state(TEST_WORKSPACE, trip)["items"] == before["items"];
        selected = plans[0];
        assert service.review_replan(TEST_WORKSPACE, trip, selected["id"], True)["status"] == "accepted";
        # Reopen the saved state rather than inspecting only the proposal response.
        saved = service.replan_state(TEST_WORKSPACE, trip);
        assert [i for i in saved["items"] if i["id"] == flight["id"]][0]["time"] == "18:00";
        assert [i for i in saved["items"] if i["id"] == walk["id"]][0] == walk;
        assert sum([i["cost_cents"] for i in saved["items"]]) == selected["projected_total_cents"];
    }
}

test "route locations persist, preserve omitted edits, clear explicitly and advance trip versions" {
    with tempfile.TemporaryDirectory() as directory {
        os.environ["TRAVEL_DB_PATH"] = os.path.join(directory, "travel.sqlite3");
        created = service.save_trip(TEST_WORKSPACE, "Japan trip", "Kyoto", "2027-04-01", "2027-04-07",
            departure_location="  Detroit (DTW)  ", return_location="Chicago (ORD)");
        assert created.departure_location == "Detroit (DTW)" and created.return_location == "Chicago (ORD)";
        saved = service.list_trips(TEST_WORKSPACE)[0];
        assert saved.departure_location == "Detroit (DTW)" and saved.return_location == "Chicago (ORD)";
        version = service.replan_state(TEST_WORKSPACE, created.id)["version"];
        # Older clients must not erase route endpoints when editing other fields.
        updated = service.save_trip(TEST_WORKSPACE, "Japan trip", "Kyoto", "2027-04-01", "2027-04-07", trip_id=created.id);
        assert updated.departure_location == "Detroit (DTW)" and updated.return_location == "Chicago (ORD)";
        edited = service.save_trip(TEST_WORKSPACE, "Japan trip", "Kyoto", "2027-04-01", "2027-04-07", trip_id=created.id, return_location="Detroit (DTW)");
        assert edited.departure_location == edited.return_location == "Detroit (DTW)";
        assert service.replan_state(TEST_WORKSPACE, created.id)["version"] > version;
        for field in ["departure_location", "return_location"] {
            caught = False;
            try {
                service.save_trip(TEST_WORKSPACE, "Japan trip", "Kyoto", "2027-04-01", "2027-04-07", trip_id=created.id, **{field: "x" * 161});
            } except ValueError { caught = True; }
            assert caught;
        }
        cleared = service.save_trip(TEST_WORKSPACE, "Japan trip", "Kyoto", "2027-04-01", "2027-04-07", trip_id=created.id,
            departure_location="", return_location="  ");
        assert cleared.departure_location == cleared.return_location == "";
    }
}

test "legacy trip databases migrate route fields without changing saved records" {
    with tempfile.TemporaryDirectory() as directory {
        os.environ["TRAVEL_DB_PATH"] = os.path.join(directory, "travel.sqlite3");
        conn = sqlite3.connect(os.environ["TRAVEL_DB_PATH"]);
        try {
            conn.execute("CREATE TABLE trips (id TEXT PRIMARY KEY, title TEXT NOT NULL, destination TEXT NOT NULL, start_date TEXT NOT NULL, end_date TEXT NOT NULL, currency TEXT NOT NULL, budget_cents INTEGER NOT NULL, notes TEXT NOT NULL)");
            conn.execute("INSERT INTO trips VALUES (?,?,?,?,?,?,?,?)", ("legacy", "Saved trip", "Boston", "2027-04-01", "2027-04-07", "USD", 100000, "Keep me"));
            conn.commit();
        } finally { conn.close(); }
        assert service.list_trips(TEST_WORKSPACE) == [];
        with unittest.TestCase().assertRaises(ValueError) { service.list_items(TEST_WORKSPACE, "legacy"); }
        conn = sqlite3.connect(os.environ["TRAVEL_DB_PATH"]);
        try {
            row = conn.execute("SELECT notes,budget_cents,departure_location,return_location FROM trips WHERE id='legacy'").fetchone();
            assert row == ("Keep me", 100000, "", "");
        } finally { conn.close(); }
    }
}

test "private browsers list only their own trips and demos and scope every trip read or write" {
    import from uuid { uuid4 }
    import from unittest.mock { patch }
    first = str(uuid4()); second = str(uuid4()); check = unittest.TestCase();
    with tempfile.TemporaryDirectory() as directory, patch.dict(os.environ, {"TRAVEL_DB_PATH": os.path.join(directory, "private.sqlite3")}) {
        a = service.save_trip(first, "First trip", "Boston", "2027-01-01", "2027-01-03");
        b = service.save_trip(first, "Second trip", "Seattle", "2027-02-01", "2027-02-03");
        demo = service.replan_demo(second); rain = service.create_planning_demo(second);
        assert {t.id for t in service.list_trips(first)} == {a.id, b.id};
        assert {t.id for t in service.list_trips(second)} == {demo["trip_id"], rain["trip_id"]};
        stop = service.save_item(first, a.id, "Boston-only stop", date="2027-01-01");
        assert not service.list_items(first, b.id);
        assert service.assistant_state(first, b.id)["trip_id"] == b.id and not service.assistant_state(first, b.id)["messages"];
        assert service.replan_state(first, b.id)["items"] == [];
        with check.assertRaises(ValueError) { service.assistant_state(second, a.id); }
        with check.assertRaises(ValueError) { service.propose_replan(second, a.id, stop.id, "delay"); }
        with check.assertRaises(ValueError) { service.save_item(second, a.id, "Wrong browser"); }
        with check.assertRaises(ValueError) { service.delete_trip(second, a.id); }
        with check.assertRaises(ValueError) { service.list_trips(""); }
        assert service.list_items(first, a.id)[0].title == "Boston-only stop";
    }
}
