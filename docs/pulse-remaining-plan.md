# Pulse: what is left

State on 2026-12-22. Design: `docs/superpowers/specs/2026-12-21-pulse-tab-design.md`.

Steps 1–4 are on `main`. Steps 5–9 are written and open as PRs, each with green CI.
**Pulse in LLR has never talked to the real Garmin API**; every screen so far was checked with invented data.

## 1. Merge steps 5–9, in this order

| PR | Branch | Step |
|---|---|---|
| #76 | `feat/pulse-charts` | Charts and detail screens |
| #77 | `feat/pulse-sessions` | Watch sessions on workouts |
| #78 | `feat/pulse-rules` | Suggestions from rules |
| #79 | `feat/pulse-ai` | Opt-in AI wording |
| #80 | `feat/pulse-background` | Background refresh and layout fixes |

GitHub shows them as conflicting only because step 4 was squash-merged. A local dry run of the steps below merged
cleanly and left `main` identical to the tested tip of step 9. For each PR, `previous` being the branch merged before it
(`feat/pulse-tab` for the first):

1. `git diff --quiet origin/main origin/<previous>` must succeed. If it doesn't, something else landed on `main`: stop.
2. On the PR's branch: `git merge -s ours origin/main`. The files don't change, so its green CI still holds.
3. Push, squash-merge.

Merge nothing else into `main` until #80 is in: `-s ours` would silently drop it.

## 2. Then merge the locked-store fix, before installing on the phone

Branch `claude/magical-ptolemy-2euaiw`. `Persistence.open` treated any failure as corruption and renamed the store.
Before the first unlock after a restart the store is unreadable, not corrupt, so a background launch then could
have shown an empty app. Step 9 adds background launches. Needs a PR: CI only runs on PRs, and this has not been compiled.
UNVERIFIED: that iOS launches the app for background refresh before the first unlock. One developer's write-up reports
it for Live Activities, which LLR already has.

## 3. Check on the physical iPhone (needs the owner)

- Enter the Garmin key under Pulse → Connect and let the first sync finish. Compare a few nights with Garmin Connect.
- Close the app mid-sync and reopen: it resumes, with no gaps.
- Open HRV and resting heart rate details, and the 90D range (never opened on screen).
- Open a workout recorded on the watch at the same time: its heart rate shows and the load is counted once.
- Turn on AI suggestions and request one rewording.
- Leave the app overnight: "last sync" shows a morning time before Pulse is opened. iOS may skip days.
- Restart the phone, wait before unlocking, then unlock and open LLR: history is intact.

Not testable without the phone: everything in this section. CI only runs unit tests on a simulator.

## 4. Known leftovers, outside Pulse

- Profile: the last card ends behind the tab bar.
- Home at large text sizes: "Month" wraps mid-word and calendar dates become "…".
