# ROADMAP.md

Development is accelerated for private use on the FR970. The eight milestones
are grouped into three implementation PRs, merged in order (PR 1 → PR 2 →
PR 3). Each PR group is one branch; its milestones may share that branch, with
a commit per milestone where practical. Each milestone keeps its own **Done
when** list, checked and reported in its PR. Physical-device testing is
deferred to PR 3 final validation; PR 1 and PR 2 validate in the simulator.

## PR groups

| PR | Milestones | Scope | Status |
|---|---|---|---|
| PR 1 — Foundation, dial and AOD | M0, M1, M2 | Repo hygiene and baseline; hybrid dial reproducing the first reference variant (D11: analog hands, digital time, date, metrics in six slot positions, typography/icons, shaded dial); dedicated AOD path; null-safe access to metrics | In review |
| PR 2 — Data and customization | M3, M4, M5 | Fields registry, themes and settings, Complications | Not started |
| PR 3 — On-device configuration, localization and final validation | M6, M7 | On-device menu, localization, extended device testing (M2 device AOD check, 48 h AOD soak, battery) | Not started |

Legend: **Scope** what changes · **Test** how to verify · **Done when**
measurable acceptance. The general definition of done in `AGENTS.md` (zero
warnings, active + low-power run, null handling, numbers recorded, docs
updated) applies to every milestone and is not repeated below.

---

## M0 — Baseline and repository hygiene (PR 1)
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
- Result (2026-12-22): done. Baseline warnings (2): no languages in the
  manifest; launcher icon 24x24 scaled to 65x65. Both removed in M1.

## M1 — Hybrid dial and visual design (PR 1)
- Scope: dial reproducing the first reference variant (D1, D11; the green
  dial of the third official preview, the only flat front view large enough
  to measure at 454 px; remaining variants follow its approval, as presets):
  analog hour/minute hands plus digital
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

## M2 — Rendering optimization and AOD (PR 1)
- Depends on: M1.
- Scope: dedicated AOD render path (`onEnterSleep`/`onExitSleep`,
  `getDisplayMode()`): black, thin outlines, time/date plus at most 2 fields;
  4 px burn-in shift cycle when `requiresBurnInProtection`; optional seconds
  hand with `setClip` (D4); profile active and AOD paths; decide Q2
  (pool-backed static buffer) from measurements; revise provisional targets (Q3).
- Test: simulator low power and Screen Heat Map (24 h simulation); profiler in
  active, AOD and seconds-on modes.
- Deferred to PR 3 final validation: **device** 24 h AOD check with photos
  (part of M7's 48 h soak).
- Done when:
  - Peak lit pixels < 10% and luminance < 10% (N-A1), recorded.
  - AOD draws no background fill and updates at most once per minute.
  - Seconds hand never drawn in AOD; off by default.
  - N-P1, N-P2, N-P3 measured and either met or revised with the numbers in
    `REQUIREMENTS.md`.

## M3 — Data field framework and correctness (PR 2)
- Depends on: PR 1 (M0-M2).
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

## M4 — Customization and themes (PR 2)
- Depends on: M1 (palette use in the renderer) and M3 (slot field ids).
- Scope: `properties.xml`, `settings.xml`, `Config` (sole validation point);
  the reference color presets (≥ 6) with AOD-dim variants; accent override; settings for
  theme, `Slot1..Slot6`, seconds, analog/digital visibility, tick style;
  live apply via `onSettingsChanged()`.
- Test: simulator *Edit Application.Properties*: every theme, every field in
  every slot, invalid and missing values.
- Done when:
  - Changes apply on the next update without restart (F-C4).
  - Invalid or missing property values fall back to defaults with no exception.
  - Each theme passes the contrast check (F-V2) and the AOD limits (N-A1).

## M5 — Advanced metrics and complications (PR 2)
- Depends on: M3.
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

## M6 — On-device configuration and interactions (PR 3)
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

## M7 — Localization, polish and final device validation (PR 3)
- Depends on: M2-M6. Translation can start once M4 settings strings are stable.
- Scope: English, Spanish, German resources and manifest `languages` (D7);
  original name and launcher icon (D9); contrast and icon pass; sideload
  package; optional store or beta-app listing (D10); final memory/timing report.
- Test: full matrix (themes × fields × units × languages × AOD); 48 h device
  AOD soak (covers M2's deferred device check); battery versus a stock face.
- Done when:
  - No user-visible literal strings remain; all three languages fit their slots.
  - All `REQUIREMENTS.md` §7 criteria met.

---

## Dependency graph

```
PR 1 (M0 ──► M1 ──► M2) ──► PR 2 (M3 ──► M4, M5) ──► PR 3 (M6 ──► M7)
```

PR groups merge in order; no group starts before the previous one has merged.
Inside a group, milestones follow their **Depends on** lines (M4 and M5 both
need M3; hold-to-launch in M6 needs M5).

## Record keeping

Provisional targets (P) are in `REQUIREMENTS.md` §5.

| Milestone | Date | Peak heap | Peak pool | Active `onUpdate` ms | AOD `onUpdate` ms | AOD lit % / luminance % | Notes |
|---|---|---|---|---|---|---|---|
| M0 | 2026-12-22 | 10.5 KB (8.4 KB steady) | n/m | n/m (no timing hook) | same as active (no AOD path) | lit: ~100% / luminance 71.06% | baseline; **AOD fails**: simulator shuts the screen off, burn-in detected |
| M1+M2 | 2026-12-22 | 22.2 KB (19.9 KB steady) of 123.8 KB | no pool failures (4 vector fonts) | 22-109 (seconds on: 81-96) | median 12, max 30 (1,449 frames, 24 h sim) | lit 3.58% / luminance 1.45% peak (24 h sim) | first design (original dial); superseded by the row below |
| M1+M2, first reference variant (D11) | 2026-12-22 | 37.3 KB of 123.8 KB | no pool failures (7 vector fonts + 412 KB static dial layer, computed 454x454x16 bpp) | median 121, p95 168, range 76-208 (48 frames; first frame 1.0 s builds the layer and loads fonts); seconds hand on | median 12, p95 14, max 68; 2 of 1,446 frames over 40 ms (51, 68) | lit 3.41% / luminance 1.59% (single frame); 24 h sim: peak luminance 1.48%, no burn-in | static layer (Q2 reopened); active frames throttled to 800+ ms when the simulator sits idle in the background, excluded |

Measurement notes: heap from *File > View Memory*; AOD luminance from the
*Screen Heat Map* 24 h simulation; lit % counted from a 454x454 *Save Screen
Capture* of the AOD frame (any non-black pixel inside the round screen,
anti-aliasing included); frame times from the debug-only `logFrame` hook
(`System.getTimer`), simulator timing only. The simulator slows to 800+ ms
per frame when it is idle in the background (it sits at ~95% CPU), so active
timings are taken from runs where it was being driven; such throttled frames
are excluded and stated in the Notes column.
