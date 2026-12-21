# Pulse: what is left

State on 2026-12-22. Design: `docs/superpowers/specs/2026-12-21-pulse-tab-design.md`.

All nine steps are on `main` (#72–#80).
**Pulse in LLR has never talked to the real Garmin API**; every screen so far was checked with invented data.

## 1. Merge the locked-store fix before installing on the phone

Branch `claude/magical-ptolemy-2euaiw`. `Persistence.open` treated any failure as corruption and renamed the store.
Before the first unlock after a restart the store is unreadable, not corrupt, so a background launch then could
have shown an empty app. Step 9 adds background launches.
UNVERIFIED: that iOS launches the app for background refresh before the first unlock. One developer's write-up reports
it for Live Activities, which LLR already has.

## 2. Check on the physical iPhone (needs the owner)

- Enter the Garmin key under Pulse → Connect and let the first sync finish. Compare a few nights with Garmin Connect.
- Close the app mid-sync and reopen: it resumes, with no gaps.
- Open HRV and resting heart rate details, and the 90D range (never opened on screen).
- Open a workout recorded on the watch at the same time: its heart rate shows and the load is counted once.
- Turn on AI suggestions and request one rewording.
- Leave the app overnight: "last sync" shows a morning time before Pulse is opened. iOS may skip days.
- Restart the phone, wait before unlocking, then unlock and open LLR: history is intact.

Not testable without the phone: everything in this section. CI only runs unit tests on a simulator.

## 3. Known leftovers, outside Pulse

- Profile: the last card ends behind the tab bar.
- Home at large text sizes: "Month" wraps mid-word and calendar dates become "…".
