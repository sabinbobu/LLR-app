# Pulse: what is left

State on 2026-12-22. Design: `docs/superpowers/specs/2026-12-21-pulse-tab-design.md`.

All nine steps are on `main` (#72–#80).
**Pulse in LLR has never talked to the real Garmin API**; every screen so far was checked with invented data.

## 1. Merge the fixes from the pre-sync review before entering a Garmin key

Branch `claude/magical-ptolemy-2euaiw` combines four reviews of client, sync, metrics and rules against Garmin-mcp.
The most serious: a 200 answer that wasn't JSON emptied a 28-day block and marked it as finished.

## 2. Check on the physical iPhone (needs the owner)

- Enter the Garmin key under Pulse → Connect and let the first sync finish. Compare a few nights with Garmin Connect.
- If "Fetching your history" returns on every visit, Garmin is refusing dates from before the account existed.
- To use another account's key, disconnect first: replacing the key keeps the old history.
- Close the app mid-sync and reopen: it resumes, with no gaps.
- Open HRV and resting heart rate details, and the 90D range (never opened on screen).
- Open a workout recorded on the watch at the same time: its heart rate shows and the load is counted once.
- Turn on AI suggestions and request one rewording.
- Leave the app overnight: "last sync" shows a morning time before Pulse is opened. iOS may skip days.
- Restart the phone, wait before unlocking, then unlock and open LLR: history is intact.

Not testable without the phone: everything in this section. CI only runs unit tests on a simulator.

## 3. Known leftovers

- Tab bar covering the end of scroll content, and the routine Undo toast: `fix/tab-bar-measured`, needs a look in the simulator.
- Pulse charts: the usual range and dashed line probably draw across gaps in the data.
