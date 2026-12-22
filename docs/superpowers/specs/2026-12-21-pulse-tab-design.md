# Pulse tab: design and build plan

Approved 2026-12-21. Ports the Garmin-mcp ("Pulse") dashboard into LLR as a fifth tab.

## Intent

One place that answers "what should I train today?" from the watch's recovery data and the sets logged in LLR.
Success: open the tab in the morning, see a verdict with its reasons, and trust the numbers behind it.

## Approaches

1. **The phone polls Garmin directly (chosen).** Matches the local-first app; no server or secrets to run. iOS decides
   when background refresh happens, so data is mainly refreshed on opening the app.
2. Deploy the Pulse Worker and read its API. Syncs with the app closed, but adds a server, five secrets and a paid plan.

## Decisions

- Garmin key and session token live in the Keychain. The key is typed by the user, never logged, never sent anywhere but Garmin.
- Garmin data has its own store, a JSON file (`PulseArchive`), not SwiftData: two years is a few hundred kilobytes, always read
  whole, and refetchable, so it needs no schema or migrations. If it won't open it is refetched. The workout store does not change.
- Raw-first sync: every response is saved to disk before it is parsed, so a fixed parser can replay it. Raw files and the
  store are excluded from backup.
- History is cut into fixed 28-day blocks, fetched newest first, one request start per second, with a request budget per run.
  A block is refetched until 14 days after it ends, then marked done (as empty if Garmin refuses its dates), so an interrupted
  sync, a watch that uploads up to two weeks late or two weeks with the app closed leaves no gap. History goes back two years.
- Field names come only from Garmin-mcp's `docs/garmin-fields.md`. This repo is public, so tests use invented values in the
  same structure, never captured responses.
- No composite "readiness score". The verdict is a rule over HRV against band, resting HR against baseline, sleep, load
  ratio and LLR's muscle recovery, and always lists its reasons.
- VO2 max has its own card and one-year chart below the signals. It moves over months, so it never counts in the verdict.
- A Garmin activity overlapping an LLR workout or run is the same session: load counts once and the watch adds heart rate.
- Rules find issues; the AI only orders and words them. If it fails, the rule text shows instead.
- AI is off until the user opts in. It gets daily summaries and rule results, never raw responses or the Garmin key.

## Non-goals

MCP server, web login, FIT decoding (LLR has the real sets), sleep-stage timeline and Body Battery curve (the captured
responses have no usable data for either), HealthKit, AI-generated workouts, writing anything to Garmin.
Garmin's personal API terms, per Garmin-mcp's README, bar commercial use, so this tab cannot ship in a commercial build.

## Constraints

iOS 17 minimum, no new dependencies, files under about 200 lines, pure logic in structs with unit tests, light and dark,
Dynamic Type, 44 pt targets, five tabs fitting a 375 pt screen.

## Build order (one PR each, build and tests green)

1. `LLR/Pulse/Garmin/`: `GarminClient`, `GarminToken`, endpoints; connection screen. Tests: token renewal inside an hour of
   expiry, one renewal on 401, backoff on 429 and 5xx honouring Retry-After, budget, one request per second.
2. `PulseArchive`, parsers, raw files, `PulseSync`. Tests: field mapping, malformed bodies, resume, long gaps.
3. `PulseMetrics`: HRV band, resting HR baseline, TRIMP, ATL/CTL/TSB, load ratio, sleep regularity. Tests: Garmin-mcp's vectors.
4. Pulse tab: verdict, four signals, not-connected / syncing / error / learning states; tab bar resized.
5. Charts and detail screens (Swift Charts): scrubbing, 7D to 1Y ranges, personal band.
6. Session matching by time overlap. Tests: overlap threshold, one-to-one matching, no double-counted load.
7. Rules ported; strength rules read LLR sets.
8. Opt-in AI suggestions through `OpenRouterClient`.
9. `BGAppRefreshTask`, then a check on the physical iPhone.

## Review focus

- A revoked or mistyped key: says so, keeps the data already synced.
- Sync cut off by the app closing: resumes without gaps.
- Nights with missing HRV or a watch left off: gaps, never zeros.
- Fewer than 21 nights of history: "learning your baseline", no verdict from thin data.
- Time zone or DST change: dates stay on Garmin's local calendar date.
