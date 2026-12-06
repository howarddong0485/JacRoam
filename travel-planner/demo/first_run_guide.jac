"""First-run guide: a card that walks a new visitor through the flight-delay demo (#81).

It sits in the page instead of covering it, so the rest of the app stays usable.
The app stores dismissal per browser and reopens the guide from Quick tour.
"""

glob GUIDE_STORAGE_KEY: str = "jacroam.first-run-guide.v1";

"""Whether this browser has dismissed the guide. Storage errors count as not dismissed."""
def:pub guideDismissed -> bool {
    browser: any = window;
    try { return browser.localStorage.getItem(GUIDE_STORAGE_KEY) == "dismissed"; } except Exception { return False; }
}

def:pub rememberGuideDismissed -> None {
    browser: any = window;
    try { browser.localStorage.setItem(GUIDE_STORAGE_KEY, "dismissed"); } except Exception {}
}

def:pub FirstRunGuide(onStart: any, onClose: any, disabled: bool = False) -> JsxElement {
    return <section className="first-run-guide card" aria-labelledby="first-run-guide-title">
        <div className="guide-heading">
            <div><p className="eyebrow">QUICK TOUR · ABOUT 2 MINUTES</p>
                <h2 id="first-run-guide-title" tabIndex={-1}>Try a flight delay</h2></div>
            <button type="button" className="text-button" aria-label="Close the quick tour" onClick={onClose}>✕</button>
        </div>
        <p>JacRoam keeps a trip working when plans change. This tour uses a sample Boston trip. Nothing is booked and no API key is needed.</p>
        <ol className="guide-steps">
            <li><strong>Open the sample trip.</strong> Select Start the demo. It creates a separate trip, so your own trips stay as they are.</li>
            <li><strong>Find backups.</strong> In step 1, find backup dinners in case you arrive late.</li>
            <li><strong>Simulate the delay.</strong> In step 2, make the flight three hours late and get revised plans.</li>
            <li><strong>Compare plans and accept one.</strong> Check what each plan changes and costs, then accept one to update the itinerary.</li>
        </ol>
        <div className="guide-actions">
            <button type="button" className="primary" disabled={disabled} onClick={onStart}>Start the demo</button>
            <button type="button" className="text-button" onClick={onClose}>Not now</button>
        </div>
        <p className="section-caption">To see this again, select Quick tour in the sidebar. For your own trips, Backup plans has the same flow under Something happened.</p>
    </section>;
}
