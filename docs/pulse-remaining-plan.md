# Pulse: what is left

State on 2026-12-22. Design: `docs/superpowers/specs/2026-12-21-pulse-tab-design.md`.

All nine steps (#72–#80) and the fixes from the pre-sync review (#84) are on `main`.
**The real Garmin API had not been tried from LLR when this was written**; every screen so far was checked with invented data.

## 1. Merge the second round of fixes

Branch `claude/magical-ptolemy-2euaiw`: history Garmin refuses, late watch uploads, switching accounts, the speed of the
suggestions card, and chart lines drawn across missing days. Data already synced is kept.

## 2. Check on the physical iPhone (needs the owner)

- Enter the Garmin key under Pulse → Connect and let the first sync finish. Compare a few nights with Garmin Connect.
- Close the app mid-sync and reopen: it resumes, with no gaps.
- Open HRV and resting heart rate details, and the 90D range (never opened on screen).
- Open a workout recorded on the watch at the same time: its heart rate shows and the load is counted once.
- Turn on AI suggestions and request one rewording.
- Leave the app overnight: "last sync" shows a morning time before Pulse is opened. iOS may skip days.
- Restart the phone, wait before unlocking, then unlock and open LLR: history is intact.

Not testable without the phone: everything in this section. CI only runs unit tests on a simulator.

## 3. Known leftovers

- Tab bar covering the end of scroll content, and the routine Undo toast: #85. Once it is in, remove the extra bottom padding in `PulseVo2View`.
- The weekend shift in sleep times is computed but not shown. Show it or drop it.
- After switching accounts, the old account's rows from more than two years ago stay. No chart reaches that far back.
