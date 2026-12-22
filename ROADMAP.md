# ROADMAP.md

Each milestone is one branch and one reviewable change. It must build, run in
the simulator and pass its own **Done when** list before it merges. Milestones
may run **in parallel when the dependency graph allows it** (see below); a
milestone never starts before its prerequisites have merged. Nothing here is
implemented yet.

Legend: **Scope** what changes · **Test** how to verify · **Done when**
measurable acceptance. The general definition of done in `AGENTS.md` (zero
warnings, active + low-power run, null handling, numbers recorded, docs
updated) applies to every milestone and is not repeated below.

---

## M0 — Baseline and repository hygiene
- Scope: add `.gitignore` for `bin/` and untrack it (`git rm -r --cached bin`)
  in its own commit (D8); confirm the current face builds and runs for
  `fr970`; record baseline heap peak, `onUpdate` time, and AOD lit % /
  luminance from the Screen Heat Map.
- Test: build with `-w`; run in simulator (active and low power); profiler,
  memory view, heat map.
- Done when:
  - `git status` is clean after a build.
  - Existing warnings are listed here (the baseline may have some; M1 removes
    them).
  - Baseline numbers are in the record table, including the (expected) AOD
    failure, as the reference for M2.

## M1 — Hybrid dial and visual design
- Scope: original dial design (D1, D11): analog hour/minute hands plus digital
  time, each hideable by a code constant until M4 adds the setting; AMOLED
  friendly background replacing the gray gradient; `Geometry` built in
  `onLayout` (tick polygons, hand outlines, sin/cos table, 6 slot anchors);
  palette constants instead of scattered literals; 12/24h digital time; the
  existing data rows keep rendering in their new positions. Each new draw
  function documents its AOD behavior; the full AOD path is M2.
- Test: hand angles at 00:00, 03:00, 06:30, 09:45, 11:59 (hour hand includes
  minutes); 12h and 24h; analog only, digital only, both; slot anchors fall
  inside the safe area (F-V3).
- Done when:
  - No `Math.sin/cos` and no array allocation for static geometry in `onUpdate`.
  - Hands within ±1° of the expected angle at every test time.
  - Owner signs off the design (screenshots in the PR).
  - Text contrast ≥ 4.5:1 against its background (F-V2).

## M2 — Rendering optimization and AOD
- Depends on: M1.
- Scope: dedicated AOD render path (`onEnterSleep`/`onExitSleep`,
  `getDisplayMode()`): black, thin outlines, time/date plus at most 2 fields;
  4 px burn-in shift cycle when `requiresBurnInProtection`; optional seconds
  hand with `setClip` (D4); profile active and AOD paths; decide Q2
  (pool-backed static buffer) from measurements; revise provisional targets (Q3).
- Test: simulator low power and Screen Heat Map (24 h simulation); profiler in
  active, AOD and seconds-on modes; **device**: 24 h AOD check with photos.
- Done when:
  - Peak lit pixels < 10% and luminance < 10% (N-A1), recorded.
  - AOD draws no background fill and updates at most once per minute.
  - Seconds hand never drawn in AOD; off by default.
  - N-P1, N-P2, N-P3 measured and either met or revised with the numbers in
    `REQUIREMENTS.md`.

## M3 — Data field framework and correctness
- Depends on: M0 for the framework; M1 for drawing into the slots.
  The `Fields` registry and readers can be built in parallel with M1/M2.
- Scope: `Fields` registry and null-safe readers; 6 slots rendered from a
  static default assignment; all F-D2 fields (steps, steps goal %, floors,
  active minutes, calories, HR, body battery, stress, battery %, weather,
  notifications, next sunrise/sunset); unit handling (°C/°F, km/mi); "no data"
  state; `SensorHistory` permission (recorded in `ARCHITECTURE.md` §2.6).
  Port the existing steps/floors/active-minutes rows first and remove their
  unchecked `.toString()` calls and literals.
- Test: each field with value / `null` / zero / maximum; imperial and metric;
  weather absent; each field in each slot at maximum text width.
- Done when:
  - Zero exceptions in the null/unavailable matrix (N-R1).
  - Every field shows `--` (or its defined unavailable state) when data is missing.
  - Text fits its slot for every field at its widest value.
  - Adding a field is one registry entry (shown in the PR diff).

## M4 — Customization and themes
- Depends on: M1 (palette use in the renderer) and M3 (slot field ids).
- Scope: `properties.xml`, `settings.xml`, `Config` (sole validation point);
  ≥ 6 original themes with AOD-dim variants; accent override; settings for
  theme, `Slot1..Slot6`, seconds, analog/digital visibility, tick style;
  live apply via `onSettingsChanged()`.
- Test: simulator *Edit Application.Properties*: every theme, every field in
  every slot, invalid and missing values.
- Done when:
  - Changes apply on the next update without restart (F-C4).
  - Invalid or missing property values fall back to defaults with no exception.
  - Each theme passes the contrast check (F-V2) and the AOD limits (N-A1).

## M5 — Advanced metrics and complications
- Depends on: M3. Can run in parallel with M4.
- Scope: F-D3 fields: SpO2, pressure/altitude, distance, phone/DND indicators
  via direct APIs; training status, recovery time, sleep score, VO2 max, race
  predictor, calendar event via Complications (D6); subscription lifecycle in
  `onStart`/settings change, with exception handling; `ComplicationSubscriber`
  permission recorded.
- Test: simulator Complication data; unsubscribed and missing Complications;
  wheelchair mode; settings change re-subscribes only the assigned ids.
- Done when:
  - Complication values update by callback only (no polling in `onUpdate`).
  - Subscriptions match the assigned slots after every settings change.
  - Each new field passes the M3 null/fit matrix.

## M6 — On-device configuration and interactions
- Depends on: M4 (settings model); hold-to-launch also needs M5.
- Scope: `getSettingsView()` menu (`Menu2`) for theme, 6 slots and toggles,
  writing properties and calling `Config.load()` (F-C7); `onPress`
  hold-to-launch for Complication-backed slots (F-C6); spike and decide Q1
  (native `WatchFaceConfig` editor, F-C8).
- Test: simulator and sideloaded device: open the menu from the Watch Face
  menu, change every setting, exit; hold on each slot type; touch disabled.
- Done when:
  - Every mobile setting is also reachable on device.
  - A change made on device is visible on the face after leaving the menu.
  - Hold on a Complication slot launches its app; hold elsewhere does nothing
    and never throws (`AppNotInstalledException` handled).
  - Q1 decision recorded in `ARCHITECTURE.md`.

## M7 — Localization, polish and final device validation
- Depends on: M2-M6. Translation can start once M4 settings strings are stable.
- Scope: English, Spanish, German resources and manifest `languages` (D7);
  original name and launcher icon (D9); contrast and icon pass; sideload
  package; optional store or beta-app listing (D10); final memory/timing report.
- Test: full matrix (themes × fields × units × languages × AOD); 48 h device
  AOD soak; battery versus a stock face.
- Done when:
  - No user-visible literal strings remain; all three languages fit their slots.
  - All `REQUIREMENTS.md` §7 criteria met.

---

## Dependency graph

```
M0 ──► M1 ──► M2 ─────────────────────────┐
  │     │                                 │
  │     └──────► M4 ──► M6 ──► M7 ◄───────┤
  │              ▲      ▲                 │
  └──► M3 ───────┴──► M5┘ ────────────────┘
```

Parallel tracks after M0:
- Track A (visual): M1 → M2.
- Track B (data): M3 registry and readers start with M0 done; slot drawing
  waits for M1. M5 follows M3 and can run alongside M4.
- M6 joins A and B; M7 closes.

## Record keeping

Provisional targets (P) are in `REQUIREMENTS.md` §5.

| Milestone | Date | Peak heap | Peak pool | Active `onUpdate` ms | AOD `onUpdate` ms | AOD lit % / luminance % | Notes |
|---|---|---|---|---|---|---|---|
| M0 | | | | | | | baseline |
