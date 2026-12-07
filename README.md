# JacRoam

**Travel Backup & Real-Time Replanning Agent**

*Safeguard your trip: pre-built Plan Bs before you go, instant replanning when disruptions strike.*

JacRoam is a travel planner built with [Jac](https://docs.jaseci.org/). It drafts a trip with you, checks the plan for risks before you leave, and rebuilds the affected part of the itinerary when something goes wrong. It works on the whole trip: a three-hour flight delay can push back the rental-car pickup, hotel check-in and dinner, and JacRoam moves or replaces them together. Nothing in your itinerary changes until you accept a plan, and nothing is ever booked, paid or canceled.

> **Status:** working MVP for EECS 449 (Fall 2026). The full flow runs end to end: plan a trip, check it for risks, prepare backups, report a disruption, compare alternatives and accept one. Disruptions are simulated or reported by you, and sample replacement inventory and prices are synthetic. See [Current limits](#current-limits).

## Try it

1. Start the app ([run it locally](#run-locally)).
2. A first-time visitor sees a **Quick tour** card. Select **Start the demo** for a two-minute walkthrough of a Boston trip with a three-hour flight delay: find backups, simulate the delay, compare the revised plans and accept one. No API key is needed.
3. The sidebar has more samples: **Explore a sample trip map**, **Walk through a flight delay** and **Try backup plans for rain**. **Quick tour** reopens the guide at any time.

## What it does

| Area | What you can do |
| --- | --- |
| **AI planner** | Chat with the Travel assistant to draft an itinerary, find alternatives, replan after a change or edit trip details. New trips start with a few optional travel-style questions (pace, who's coming, kids, pets, step-free access, budget style) that the assistant plans with. Places it recommends appear as cards you can add to the itinerary or use as a backup. Every draft is checked by the server and shown as before/after changes. Chats and drafts are saved with the trip, but the itinerary changes only when you review and accept a draft. Requires an OpenAI API key (the server's or your own). |
| **Route and Itinerary** | Plan multi-city routes with time zones and transfer buffers. See the itinerary as a map or a list, with numbered stops, category colors, place details, photo thumbnails and recorded flight tracks. Alerts on the trip overview point to the stops at risk. On a phone, trips sit behind a Trips button and sections move to a bottom bar. |
| **Backup plans → Check my trip** (before you go) | Risk rules flag tight connections, rain during outdoor activities, long drives, opening-hour problems and booking terms (refund amounts and free-cancellation deadlines). Each risk shows its severity, rule, affected items and evidence, plus a likelihood when one is known (such as the chance of rain). JacRoam then prepares alternatives and checks each against traveler requirements (dietary, pet, child and accessibility), opening hours, travel time, the whole-trip budget and evidence freshness. Compare totals and changes, then accept one. |
| **Backup plans → Something happened** (during the trip) | Report a delay or cancellation. Linked items move with it, fixed items stay as they are, and revised plans are checked for timing, links and budget. Pick one, or build your own combination of backups. |
| **Bookings, Packing list, Budget** | Manage reservations, essentials, planned and paid costs. |

Each browser profile gets its own private workspace, and each trip keeps its own itinerary, chat history and drafts.

## How it works

```mermaid
flowchart TD
    A[Trip, route and traveler details] --> B[Risk rules]
    B --> C[Check my trip: generate alternatives]
    C --> D[Validate: requirements, hours, travel time, budget, evidence]
    E[Something happened: delay or cancellation] --> F[Move linked items and repair the affected part]
    F --> G[Check timing, links, fixed items and budget]
    D --> H[Compare alternatives]
    G --> H
    H --> I{Traveler decides}
    I -->|Accept| J[Version-safe itinerary update]
    I -->|Keep current plan or ask for others| C
    J --> B
```

Deterministic code is the source of truth for time, money and validation. The language model drafts plans in the AI planner, can choose among plans that already passed every check, and explains trade-offs. Its output is schema-checked and never written to the itinerary without your review. A plan whose trip changed in the meantime is rejected instead of being applied.

## Run locally

Supported platforms: macOS on Apple silicon, and Linux on x86-64 or ARM64. Native Windows is not supported; WSL 2 with Ubuntu should work like Linux x86-64, but it is not part of CI. You need Python 3.14, Git, Bash and curl.

```bash
git clone https://github.com/howarddong0485/JacRoam.git
cd JacRoam
bash scripts/setup.sh
cd travel-planner
../.tools/jac-0.37.23 run --dev travel
```

Open the App URL that Jac prints. `setup.sh` downloads a checksum-verified Jac 0.37.23 and creates the Python environment.

### Open it on a phone

Connect the phone to the same Wi-Fi as the computer, then start JacRoam so other devices on the network can reach it (one server serves both the app and the API):

```bash
../.tools/jac-0.37.23 run --no-dev --host 0.0.0.0 --port 8000 travel
```

Find the computer's local IP address (on a Mac, `ipconfig getifaddr en0`) and open `http://<that IP>:8000` in the phone's browser. On a phone, your trips are behind the **Trips** button at the top, and the trip sections are in the bar at the bottom. If macOS asks whether to accept incoming connections, select Allow. Some campus and public Wi-Fi networks block connections between devices; if the page does not load, use a home network or the phone's hotspot.

The samples, Backup plans and Something happened work without any keys. For the AI planner, either enter your own OpenAI key under **OpenAI API key** in the Travel assistant (kept only in browser memory for that session), or copy `travel-planner/.env.example` to `travel-planner/.env` and set `OPENAI_API_KEY`. Supplier lookups (LiteAPI, Geoapify, Expedia) are optional and need their own keys; see [free providers](docs/FREE_PROVIDERS.md).

## Tests

```bash
bash scripts/verify.sh
```

This runs the type checker, about 1,400 offline tests (model calls are stubbed), both client builds, the planning demo, a sealed package build and HTTP smoke tests against the source and the package. CI runs the same script on every pull request. Browser regressions (Playwright, `travel-planner/tests/*.browser.cjs`) run against a local server and are not part of CI; see [how to run them](travel-planner/README.md#browser-regression-check).

## Current limits

- **No live monitoring.** JacRoam does not watch flight status or weather feeds. Disruptions come from you or from the samples, and weather risks need a saved forecast (the samples include one).
- **Synthetic inventory.** Check my trip has sample replacement inventory for Boston trips in USD; other trips get rescheduling options that reuse their saved items. Something happened uses simulated backups. Live supplier lookups need provider keys and are not configured on the hosted preview yet (#65).
- **Two planning paths.** Check my trip uses the shared validation (traveler requirements, booking terms, evidence). Something happened uses the dependency-aware repair engine, which checks timing, links, fixed items and budget but not traveler requirements or booking terms. The team decided to keep both (#18).
- **Payment timing is not modeled.** Comparisons never show a "cash due now" amount, and refunds are never assumed.
- **The AI planner needs an OpenAI key** and uses estimated prices; check prices, hours and policies before relying on them.
- **No license yet.** See [License](#license).

Open work is tracked in [GitHub issues](https://github.com/howarddong0485/JacRoam/issues).

## Documentation

- [App guide](travel-planner/README.md): every feature, the CLI, demos and browser tests.
- [Check my trip: connected backup planning](travel-planner/planning/README.md) and [policy and risk rules](travel-planner/POLICY_AND_RISK.md).
- [Something happened: disruption repair](travel-planner/replan/README.md).
- [Journey planning](docs/JOURNEY_PLANNING.md): multi-city routes for the AI planner.
- [Setup and complete verification](docs/LOCAL_VERIFICATION.md), including the sealed package.
- [Free providers](docs/FREE_PROVIDERS.md), [Expedia](docs/EXPEDIA.md) and [data sources](docs/DATA_SOURCES.md).
- [Architecture](docs/ARCHITECTURE.md).
- Planning records from October and November 2026, kept for history: [MVP status](docs/MVP_STATUS.md), [progress report](docs/PROGRESS.md), [implementation plan](docs/IMPLEMENTATION_PLAN.md), [roadmap](docs/ROADMAP.md), [contract review](docs/CONTRACT_REVIEW.md) and [agentic AI assessment](docs/AGENTIC_AI_ASSESSMENT.md). The GitHub issues are the current status.

## Team

Based on each member's merged pull requests.

| Member | What they built | Pull requests |
| --- | --- | --- |
| Gehao Dong (`howarddong0485`) | The backup-planning pipeline: Plan B/C previews, full-trip validation, snapshots and history, candidate selection, and connected multi-plan backups with shared validation and traveler review. Also the map and list itinerary, multi-city journeys, map tools and flight tracks for the assistant, private workspaces, supplier inventory, the risk-panel details, merging Replan into Backup plans, the first-run guide, readable chat replies with plain sample labels, trip alert cards, place cards in chat, one assistant entry point, itinerary cards with numbered map pins, travel-style questions for new trips, and the phone layout with category colors and photo thumbnails. | #15, #23, #30–#32, #35, #36, #38, #48, #51, #56, #58–#62, #76–#78, #83, #86, #87, #94, #101–#106 |
| Zhanhao Liu (`JackyLiuhh`) | The original Roam trip planner, dependency-aware replanning with Jac LLM selection, the guided backup and replan demo, the conversational AI planner with pet preferences and personal API keys, departure/return locations with animated routes, and the business theme. | #6, #19, #21, #25, #43, #47 |
| Mohymin Islam (`mohymin-i`) | Cancellation-terms and risk panels with readable backup plan cards, refund-extraction fixes, simpler UI copy and themes, map place-search and city fixes, the chat web-search setting, clickable chat source links that prefer primary pages, and explanations for canceled multi-city transport. | #45, #52–#54, #71–#75, #84 |
| Daniel Hu (`daniel24608`) | The traveler profile contract, mandatory requirement filters (pass, fail or unknown), the budget ledger, pet requirement keys and the line-by-line cost breakdown for proposed plans. | #22, #24, #27, #49, #85 |
| `czhobro` | Evidenced cancellation policies, cancellation tracking and risk rules, and the delay impact on linked items. | #16, #55 |


## License

No license has been selected yet. The team should choose one before inviting outside reuse.
