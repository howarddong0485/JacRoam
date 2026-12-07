"""Short travel-style questions shown right after a trip is created, and again from the AI planner."""
import from workspace { workspaceKey }
import from server.main { trip_setup, save_trip_setup }

glob PACES: list[tuple[str, str, str]] = [("relax", "Relax", "1–2 things a day"), ("balanced", "Balanced", "2–3 things a day"), ("intense", "Intense", "4–6 things a day")];
glob TRAVELERS: list[tuple[str, str]] = [("solo", "Just me"), ("couple", "Couple"), ("family", "Family"), ("group", "Friends")];
glob BUDGETS: list[tuple[str, str]] = [("budget", "Budget"), ("midrange", "Mid-range"), ("comfort", "Comfort")];

def:pub TripSetup(trip_id: str, trip_name: str, onDone: any) -> JsxElement {
    has answers: dict[str, any] = {"pace": "balanced", "travelers": "", "children": False, "pets": False, "step_free": False, "budget_style": ""},
        failure: str = "", busy: bool = False, loaded: bool = False, version: int = 0;
    async def load(message: str) -> None {
        loaded = False; failure = "";
        try {
            saved = await trip_setup(workspace_key=await workspaceKey(), trip_id=trip_id);
            # Start from the trip's saved pace and pet setting, so saving never resets them to defaults.
            answers = {"pace": saved["preferences"]["pace"], "travelers": saved["travelers"], "children": saved["children"],
                "pets": saved["preferences"]["pet_friendly"], "step_free": saved["step_free"], "budget_style": saved["budget_style"]};
            version = saved["trip_version"]; loaded = True; failure = message;
        } except Exception { failure = "Could not load your saved preferences."; }
        # Move focus to the questions once they are on screen so keyboard and screen-reader users land on them.
        window.requestAnimationFrame(lambda { heading: any = document.getElementById("trip-setup-title"); if heading { heading.focus(); } });
    }
    async can with [trip_id] entry { await load(""); }
    def pick(key: str, value: any) -> None {
        fresh = {**answers}; fresh[key] = value; answers = fresh;
    }
    async def save(e: FormEvent) -> None {
        e.preventDefault(); if busy { return; }
        busy = True; failure = "";
        try {
            await save_trip_setup(workspace_key=await workspaceKey(), trip_id=trip_id, pace=answers["pace"],
                travelers=answers["travelers"], children=answers["children"], pets=answers["pets"],
                step_free=answers["step_free"], budget_style=answers["budget_style"], expected_version=version);
            onDone(True);
        } except Exception as exc {
            message = str(exc) or "Could not save your answers. Try again.";
            # Another change landed first: show the trip's current answers so nothing is overwritten unseen.
            if "changed" in message { await load("Your trip changed since these questions opened. Check the current answers and save again."); }
            else { failure = message; }
        }
        finally { busy = False; }
    }
    def chips(name: str, key: str, options: list[any]) -> JsxElement {
        return <div className="setup-chips" role="group" aria-label={name}>{[
            <button key={option[0]} type="button" aria-pressed={answers[key] == option[0]} disabled={busy}
                onClick={lambda { pick(key, "" if answers[key] == option[0] and key != "pace" else option[0]); }}>
                <strong>{option[1]}</strong>{<small>{option[2]}</small> if len(option) > 2 else None}</button>
            for option in options]}</div>;
    }
    def toggle(key: str, label: str) -> JsxElement {
        return <label className="setup-toggle"><input type="checkbox" checked={answers[key]} disabled={busy}
            onChange={lambda (e: any) { pick(key, e.target.checked); }}/>{label}</label>;
    }
    if not loaded {
        # Without the saved preferences the form stays closed, so it can't overwrite them with defaults.
        return <section className="trip-setup panel" aria-labelledby="trip-setup-title" aria-busy={not failure}>
            <h2 id="trip-setup-title" tabIndex={-1}>How do you like to travel?</h2>
            {(<p className="field-error" role="alert">{failure} <button type="button" className="text-button" onClick={lambda { onDone(False); }}>Close</button></p>) if failure else <p className="muted">Loading your preferences…</p>}
        </section>;
    }
    return <section className="trip-setup panel" aria-labelledby="trip-setup-title">
        <form onSubmit={save}>
            <div className="trip-setup-head">
                <div><h2 id="trip-setup-title" tabIndex={-1}>How do you like to travel?</h2>
                    <p>A few quick answers so the assistant plans {trip_name or "this trip"} your way. Every question is optional.</p></div>
            </div>
            <fieldset><legend>Pace</legend>{chips("Pace", "pace", PACES)}</fieldset>
            <fieldset><legend>Who's coming?</legend>{chips("Who's coming?", "travelers", TRAVELERS)}
                <div className="setup-toggles">{toggle("children", "Kids are coming")}{toggle("pets", "Bringing a pet")}{toggle("step_free", "Need step-free access")}</div></fieldset>
            <fieldset><legend>Budget style</legend>{chips("Budget style", "budget_style", BUDGETS)}</fieldset>
            {<p className="field-error" role="alert">{failure}</p> if failure else None}
            <div className="trip-setup-actions">
                <button type="submit" className="primary" disabled={busy}>{"Saving…" if busy else "Save preferences"}</button>
                <button type="button" className="text-button" disabled={busy} onClick={lambda { onDone(False); }}>Skip for now</button>
            </div>
        </form>
    </section>;
}
