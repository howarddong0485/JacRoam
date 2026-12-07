"""Trip overview alert cards: what is at risk, when, why, and one way to act on it."""
import from workspace { workspaceKey }
import from server.main { trip_alerts }

def:pub TripAlerts(trip_id: str, items: any, onAlternatives: any, disabled: bool = False) -> JsxElement {
    browser: any = window;
    has alerts: list[dict[str, any]] = [], hidden: list[str] = [], open: str = "", failure: bool = False,
        sequence: Ref[int] = Ref(0);
    storeKey = "jacroam.dismissed-alerts." + trip_id;
    async def load -> None {
        sequence.current += 1; request = sequence.current;
        try {
            fresh = await trip_alerts(workspace_key=await workspaceKey(), trip_id=trip_id);
            if request == sequence.current { alerts = fresh; failure = False; }
        } except Exception { if request == sequence.current { failure = True; } }
    }
    can with entry {
        try { hidden = browser.JSON.parse(browser.localStorage.getItem(storeKey) or "[]"); } except Exception { hidden = []; }
    }
    # Any saved change to the itinerary (rename, reschedule, accept a plan) reloads the alerts.
    can with [trip_id, items] entry { load(); }
    def dismiss(key: str) -> None {
        hidden = hidden + [key];
        try { browser.localStorage.setItem(storeKey, browser.JSON.stringify(hidden)); } except Exception {}
    }
    visible = [alert for alert in alerts if alert["signature"] not in hidden];
    <section className="trip-alerts" aria-label="Trip alerts" hidden={len(visible) == 0 and not failure}>
        {(<p className="alert-failure" role="status">Couldn't check this trip for risks just now.
            <button type="button" className="text-button" onClick={load}>Try again</button></p>) if failure else None}
        {[<article className="alert-card" key={alert["signature"]} data-tone={alert["status"]}>
            <span className="alert-icon" aria-hidden="true">{"☂" if "weather" in alert["category"] else "!"}</span>
            <div className="alert-body">
                <p className="alert-when">{(alert["when"] + " · " if alert["when"] else "") + ("Detected risk" if alert["status"] == "flagged" else "Not confirmed yet")}</p>
                <h3>{alert["summary"]}</h3>
                {(<p className="alert-items">{"Affects " + alert["items"]}</p>) if alert["items"] else None}
                {(<p className="alert-items">Confirm or update it in Check my trip before looking for alternatives.</p>) if alert["status"] != "flagged" else None}
                <div className="alert-actions">
                    <button type="button" className="primary" disabled={disabled} onClick={lambda { onAlternatives(alert["id"]); }}>
                        {"See alternatives →" if alert["status"] == "flagged" else "Confirm details →"}</button>
                    <button type="button" className="text-button" aria-expanded={open == alert["signature"]}
                        onClick={lambda { open = "" if open == alert["signature"] else alert["signature"]; }}>Why?</button>
                    <button type="button" className="text-button" aria-label={"Dismiss alert: " + alert["summary"]} onClick={lambda { dismiss(alert["signature"]); }}>Dismiss</button>
                </div>
                {(<div className="alert-why"><dl className="risk-facts">{[<div key={row[0]}><dt>{row[0]}</dt><dd>{row[1]}</dd></div> for row in alert["facts"]]}</dl>
                    <p>{alert["next_step"]}</p></div>) if open == alert["signature"] else None}
            </div>
        </article> for alert in visible]}
    </section>
}
