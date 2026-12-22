# ROADMAP.md

Each milestone is small, builds on the previous, and is **independently
testable** in the simulator (device test where noted). Each ends with a
recorded memory peak and a commit. No milestone starts before the previous
acceptance list passes. Nothing here is implemented yet.

Legend: **Scope** what changes · **Test** how to verify · **Done when** acceptance.

---

## M0 — Baseline and hygiene
- Scope: confirm the current face builds and runs for `fr970`; record baseline
  memory and `onUpdate` time; untrack `bin/` via `.gitignore` (D8); add build
  and run commands to `AGENTS.md`.
- Test: build with `-w`; run in simulator; capture memory and timing.
- Done when: zero warnings (or warnings listed), baseline numbers in this file,
  `git status` clean after a build.
- Baseline numbers: _to be recorded_.

## M1 — Null-safety and unit correctness
- Scope: guard `steps`, `floorsClimbed`, `activeMinutesWeek`, weather,
  notification count; honor `is24Hour` and `temperatureUnits`; move literals to
  string resources.
- Test: simulator data editor with each value null; switch units and 12/24h.
- Done when: no exception in the null matrix; visuals unchanged otherwise.

## M2 — Geometry and precompute
- Scope: introduce `Geometry` (computed in `onLayout`), precomputed tick
  polygons and gradient color table; replace magic numbers in existing draw code.
- Test: pixel-compare screenshots vs. M0 (should be identical); timing lower.
- Done when: identical output; `onUpdate` time and allocations reduced and recorded.

## M3 — Theme system
- Scope: `Theme` palettes; replace literal colors in the existing draw code with
  theme lookups; one theme reproduces the current look.
- Test: switch theme constant in code; all theme screenshots reviewed for contrast.
- Done when: ≥ 6 palettes defined; current look is theme 0 and unchanged.

## M4 — Settings infrastructure
- Scope: `properties.xml`, `settings.xml`, `Config`; theme chooser wired to
  `onSettingsChanged`.
- Test: change theme in simulator's app settings editor; live update, no restart.
- Done when: theme changes apply immediately; defaults restore correctly.

## M5 — Always-on display path (v1)
- Scope: `onEnterSleep/ExitSleep` mode flag; dedicated AOD render (black,
  outlines, time/date only); burn-in pixel shift if required.
- Test: simulator low-power and burn-in modes; count lit pixels (≲ 10-15% ⚠);
  **device**: 24 h soak, photo check.
- Done when: AOD never draws gradient or large fills; updates once per minute.

## M6 — Data field framework
- Scope: `Fields` registry + `DataHub`; render N slots from a static default
  assignment; fields: steps, floors, active minutes, calories, battery, HR,
  weather, notifications (existing ones ported first).
- Test: each field with value / null / zero / max; text fits in slot.
- Done when: adding a field is one registry entry; no exception in the matrix.

## M7 — Customizable slots
- Scope: slot assignment settings (`Slot1..N`); `SensorHistory` fields (body
  battery, stress, SpO2) + `SensorHistory` permission; "no data" states.
- Test: assign every field to every slot in the settings editor.
- Done when: all slot × field combinations render within bounds.

## M8 — Hybrid dial (original design)
- Scope: finalize D1; analog hour/minute hands (anti-aliased), digital time per
  design, goal progress arcs, optional seconds (D4). Replace the gray gradient
  with an original AMOLED-friendly background.
- Test: hand angles at 00:00, 03:00, 06:30, 09:45, 11:59; overlap with slots;
  seconds only when awake; timing and memory budgets.
- Done when: visual design signed off by owner; budgets (N-M1, N-P1) met.

## M9 — Complications (long tail)
- Scope: `Complications` adapter, subscribe/unsubscribe lifecycle; fields such
  as training status, recovery time, sleep score, sunrise/sunset, VO2.
- Test: simulator complication data; unsubscribe on settings change; memory.
- Done when: new fields appear in settings and update by callback only.

## M10 — Polish, localization, release
- Scope: languages (D7), icons pass, contrast audit, descriptions, store assets
  (D9, D10), final 48 h device soak, memory/timing report.
- Test: full matrix (themes × fields × units × AOD); device soak.
- Done when: all `REQUIREMENTS.md` §7 criteria met.

---

## Dependency graph

M0 → M1 → M2 → M3 → M4 → M5 → M6 → M7 → M8 → M9 → M10
(M5 may run in parallel with M6 once M4 is done.)

## Record keeping

| Milestone | Date | Peak memory | `onUpdate` ms | AOD lit % | Notes |
|---|---|---|---|---|---|
| M0 | | | | n/a | |
