# Pulse: what is left

State on 2026-12-22. Design: `docs/superpowers/specs/2026-12-21-pulse-tab-design.md`.

All nine steps (#72–#80), two rounds of review fixes (#84, #86), the tab bar fix (#85) and VO2 max are on `main`.
**The real Garmin API had not been tried from LLR when this was written**; every screen so far was checked with invented data.

## 1. Check on the physical iPhone (needs the owner)

- Enter the Garmin key under Pulse → Connect and let the first sync finish. Compare a few nights with Garmin Connect.
- Close the app mid-sync and reopen: it resumes, with no gaps.
- Open HRV and resting heart rate details, and the 90D range (never opened on screen).
- Open VO2 max (never opened on screen). Garmin Connect may show the same figure rounded. No card means no estimate in the past year.
- Open a workout recorded on the watch at the same time: its heart rate shows and the load is counted once.
- Turn on AI suggestions and request one rewording.
- Leave the app overnight: "last sync" shows a morning time before Pulse is opened. iOS may skip days.
- Restart the phone, wait before unlocking, then unlock and open LLR: history is intact.

Not testable without the phone: everything in this section. CI only runs unit tests on a simulator.

## 2. Known leftovers

- Delete a routine and check that Undo shows above the tab bar; the layout test does not cover it.
- Cycling VO2 max is not read: the captured responses had none, so its format is unknown.
- The weekend shift in sleep times is computed but not shown. Show it or drop it.
- After switching accounts, the old account's rows from more than two years ago stay. No chart reaches that far back.
