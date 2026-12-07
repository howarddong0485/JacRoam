"""Isolated browser-test seed for place cards, with a synthetic reply and no model calls.
Run with the browser-test server's TRAVEL_DB_PATH: jac run tests/seed_place_cards.jac"""
import from tests.workspace_fixture { TEST_WORKSPACE }
import json;
import from uuid { uuid4 }
import from unittest.mock { patch }
import server.main as api;
import assistant.provider as provider;
with entry {
    id = api.save_trip(TEST_WORKSPACE, "Place cards browser regression", "Boston", "2031-04-01", "2031-04-03", "USD", "800").id;
    reply = {"answer": "Indoor options for a rainy morning:\n"
            + "- **Museum of Science**, 1 Science Park — Opens at 9:00 a.m. Admission is $33 per adult.\n"
            + "- **Union Oyster House restaurant**, 41 Union Street — a historic lunch stop.\n"
            + "- **Tip:** book timed tickets ahead.",
        "sources": [{"url": "https://www.mos.org/visit/hours", "title": "Hours and Pricing | Museum of Science"}], "plans": []};
    with patch.object(provider, "generate", return_value=reply), patch.object(provider, "request", side_effect=RuntimeError("Network disabled in synthetic test")) {
        api.assistant_chat(TEST_WORKSPACE, id, "Indoor ideas if it rains?", "ask", True, str(uuid4()));
    }
    print(json.dumps({"trip_id": id}));
}
