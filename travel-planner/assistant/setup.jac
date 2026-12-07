"""Answers to the short travel-style questions asked when a trip is created.

Stored per trip and passed to the assistant with the trip's preferences, so AI
drafts and answers use them. Pace and pets also update the trip preferences.
"""
import json;

glob TRAVELERS: list[str] = ["solo", "couple", "family", "group"];
glob BUDGET_STYLES: list[str] = ["budget", "midrange", "comfort"];
glob DEFAULTS: dict[str, any] = {"answered": False, "travelers": "", "children": False, "pets": False, "step_free": False, "budget_style": ""};

def install(conn: any) -> None {
    conn.execute("CREATE TABLE IF NOT EXISTS assistant_trip_setup (trip_id TEXT PRIMARY KEY REFERENCES trips(id) ON DELETE CASCADE, payload TEXT NOT NULL)");
    conn.commit();
}

def read(conn: any, trip_id: str) -> dict[str, any] {
    row = conn.execute("SELECT payload FROM assistant_trip_setup WHERE trip_id=?", (trip_id,)).fetchone();
    return {**DEFAULTS, **json.loads(row["payload"]), "answered": True} if row else dict(DEFAULTS);
}

"""Validate the answers; an empty travelers or budget style means the traveler skipped that question."""
def clean(travelers: any, children: any, pets: any, step_free: any, budget_style: any) -> dict[str, any] {
    if travelers not in TRAVELERS + [""] { raise ValueError("Choose who is coming: just me, a couple, a family or a group."); }
    if budget_style not in BUDGET_STYLES + [""] { raise ValueError("Choose a budget style: budget, mid-range or comfort."); }
    for (label, value) in (("Children", children), ("Pets", pets), ("Step-free access", step_free)) {
        if type(value) is not bool { raise ValueError(label + " must be true or false."); }
    }
    return {"travelers": travelers, "children": children, "pets": pets, "step_free": step_free, "budget_style": budget_style};
}

"""Store the answers; a change bumps the trip version so earlier AI drafts are reviewed again."""
def save(conn: any, trip_id: str, answers: dict[str, any]) -> None {
    before = read(conn, trip_id);
    if before["answered"] and {key: before[key] for key in answers} == answers { return; }
    conn.execute("UPDATE trip_versions SET version=version+1 WHERE trip_id=?", (trip_id,));
    conn.execute("INSERT INTO assistant_trip_setup VALUES (?,?) ON CONFLICT(trip_id) DO UPDATE SET payload=excluded.payload",
        (trip_id, json.dumps(answers, sort_keys=True)));
}
