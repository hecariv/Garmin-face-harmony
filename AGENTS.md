# AGENTS.md — Working agreement for AI agents and contributors

Read this file first. Then read `REQUIREMENTS.md`, `ARCHITECTURE.md`, `ROADMAP.md`.

## Project

Garmin Connect IQ watch face for the **Forerunner 970** (`fr970`): a hybrid
(analog + digital) face with customizable data fields and color themes. It takes
its cues from Pure Harmony TiM. The owner reports authorization from the
original developer (recorded 2026-12-22, `ARCHITECTURE.md` D11) to reproduce
its *visual design*: match the official preview images' geometry, proportions,
typography, spacing, hands, icons, backgrounds and metric placement. Everything
is drawn with primitives and system fonts; no artwork is extracted or traced
from the previews, and only assets supplied by the authorizing developer may be
added. The app keeps its own name and launcher icon (D9).

- App type: `watchface`, entry class `first_proyectoApp` (`manifest.xml`).
- Target: `fr970` only. 454x454 round AMOLED, 16 bpp, API level 6.0 group
  (`minApiLevel="6.0.2"`).
- **Watch-face heap limit: 131,072 bytes (128 KB)** for code, data, stack and
  objects. This is the main design constraint. Bitmaps, fonts and buffered
  bitmaps load into a separate, shared 3 MiB graphics pool (API 4.0+) that the
  system may evict (`ARCHITECTURE.md` §3).
- SDK installed locally: Connect IQ SDK 9.2.0 (macOS).
  Device data: `~/Library/Application Support/Garmin/ConnectIQ/Devices/fr970/`.

## Repository layout

| Path | Purpose |
|---|---|
| `source/first-proyectoApp.mc` | `AppBase` subclass, returns the initial view |
| `source/first-proyectoView.mc` | `WatchFace` subclass: active and AOD render paths, icons |
| `source/Geometry.mc` | static dial geometry built in `onLayout`, hand rotation, burn-in shift |
| `source/Theme.mc` | color presets as data (palette + flags); only GREEN until the first variant is approved |
| `source/Metrics.mc` | null-safe readers for the slot metrics (registry comes in M3) |
| `source/GeometryTest.mc` | unit tests (`--unit-test`, `monkeydo ... -t`) |
| `resources/` | strings, drawables (launcher icon) |
| `docs/screenshots/` | simulator captures referenced by PRs |
| `build.sh` | wrapper for the build command below (`KEY=... ./build.sh`) |
| `manifest.xml`, `monkey.jungle` | product, permissions, languages, build config |
| `bin/` | **build output**; ignored and untracked since M0 (D8) |

## Rules

1. **Preserve existing code.** Do not delete or rewrite `source/*.mc` wholesale.
   Evolve it in small steps, one roadmap milestone at a time. Keep the current
   look working until a milestone explicitly replaces it.
2. **One PR group per change.** Milestones are grouped into three PRs
   (`ROADMAP.md`, *PR groups*). Each PR group is one branch; its milestones may
   be combined in that branch, with a separate commit per milestone where
   practical. Every milestone's **Done when** checks still apply and are
   reported in the PR. A PR group must build, run in the simulator and pass
   those checks before it merges, and starts only after the previous group has
   merged.
3. **Never hand-edit** `bin/`, `manifest.xml`'s generated header comment, or
   anything under `bin/gen`.
4. **Null-safety is mandatory.** Every `ActivityMonitor`, `Weather`,
   `SensorHistory`, `Complications` and `Activity` value can be `null`.
   Never call `.toString()`, `.format()` or arithmetic on an unchecked value.
5. **No allocation in hot paths.** `onUpdate` must not build large arrays or
   dictionaries, or call `Math.sin/cos` for static geometry. Precompute in
   `onLayout` or on settings change.
6. **Always-on display is a first-class mode**, not an afterthought. Any new
   drawing code must say what it does in low-power mode.
7. **Strings are resources** (`resources/strings`), not literals, so the face can
   be localized. The current code has Spanish literals ("PASOS"); migrate them
   when touched.
8. **Do not add permissions** to `manifest.xml` without recording why in
   `ARCHITECTURE.md` §2.6. Use the exact ids from the SDK (`SensorHistory`,
   `ComplicationSubscriber`, `UserProfile`).
9. **No network, no background service** unless a milestone requires it.
10. Comments in code: English for new code. Existing Spanish comments may stay.
11. **Settings are validated in one place** (`Config.load()`), whichever path
    wrote them: mobile settings, the on-device menu or defaults.

## Build and test

Commands assume `$SDK` is the SDK `bin` directory (its path is in
`~/Library/Application Support/Garmin/ConnectIQ/current-sdk.cfg`) and a developer
key exists at `$KEY`.

```sh
# build
$SDK/monkeyc -d fr970 -f monkey.jungle -o bin/firstproyecto.prg -y $KEY -w
# run in simulator
$SDK/connectiq &
$SDK/monkeydo bin/firstproyecto.prg fr970
# unit tests
$SDK/monkeyc -d fr970 -f monkey.jungle -o /tmp/test.prg -y $KEY -w --unit-test
$SDK/monkeydo /tmp/test.prg fr970 -t
```

- Treat compiler warnings as defects; build with `-w` and keep it clean.
- Use the simulator for layout and logic. Physical-device testing (M2's
  device AOD check, the 48 h AOD soak, battery) is deferred to final
  validation in PR 3; PR 1 and PR 2 validate AOD in the simulator
  (low-power / burn-in settings, Screen Heat Map).
- Simulator memory and "Profiler" views are the source of truth for the heap
  and pool budgets; *File > View Screen Heat Map* for AOD lit pixels and
  luminance (< 10% each). Record the numbers after each milestone in
  `ROADMAP.md`.
- Test settings with *File > Edit Persistent Storage > Edit
  Application.Properties*. A sideloaded `.prg` has no Garmin Connect settings;
  use the on-device menu or a store beta app (`ARCHITECTURE.md` §3).
- Sideloading to newer devices needs SDK 7.4.3 or later (installed: 9.2.0).

## Definition of done (per PR; milestone checks inside)

- Builds with zero warnings for `fr970`.
- Runs in the simulator in both active and low-power modes without exceptions.
- Every data source handles `null` and "unavailable".
- Peak memory and per-update time recorded; documented limits met and
  provisional (P) targets met or revised with measurements (`REQUIREMENTS.md` §5).
- Docs updated if behavior or architecture changed.
- Each included milestone's **Done when** list is met (or explicitly deferred
  per `ROADMAP.md`) and reported in the PR description.

## Git

- One branch per PR group; small commits, one milestone each where practical.
- Do not commit signing keys or `.iq` exports.
- `bin/` is ignored and untracked (M0); never force-add build output.
