# AGENTS.md — Working agreement for AI agents and contributors

Read this file first. Then read `REQUIREMENTS.md`, `ARCHITECTURE.md`, `ROADMAP.md`.

## Project

Garmin Connect IQ watch face for the **Forerunner 970** (`fr970`): a hybrid
(analog + digital) face with customizable data fields and color themes. It takes
its *functionality* cues from Pure Harmony TiM. The *visual design must be
original*: no copied layouts, assets, names, or branding.

- App type: `watchface`, entry class `first_proyectoApp` (`manifest.xml`).
- Target: `fr970` only. 454x454 round AMOLED, 16 bpp, API level 6.0 group
  (`minApiLevel="6.0.2"`).
- **Watch-face memory limit: 131,072 bytes (128 KB)** for code, data and
  resources loaded at runtime. This is the main design constraint.
- SDK installed locally: Connect IQ SDK 9.2.0 (macOS).
  Device data: `~/Library/Application Support/Garmin/ConnectIQ/Devices/fr970/`.

## Repository layout

| Path | Purpose |
|---|---|
| `source/first-proyectoApp.mc` | `AppBase` subclass, returns the initial view |
| `source/first-proyectoView.mc` | `WatchFace` subclass, all rendering today |
| `resources/` | strings, drawables (launcher icon), `layouts/layout.xml` (unused) |
| `manifest.xml`, `monkey.jungle` | product, permissions, languages, build config |
| `bin/` | **build output**, currently tracked by git (see Open Decisions in `ARCHITECTURE.md`) |

## Rules

1. **Preserve existing code.** Do not delete or rewrite `source/*.mc` wholesale.
   Evolve it in small steps, one roadmap milestone per change. Keep the current
   look working until a milestone explicitly replaces it.
2. **One milestone at a time.** Each milestone in `ROADMAP.md` must build, run
   in the simulator, and pass its own acceptance checks before the next starts.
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
   `ARCHITECTURE.md`.
9. **No network, no background service** unless a milestone requires it.
10. Comments in code: English for new code. Existing Spanish comments may stay.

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
```

- Treat compiler warnings as defects; build with `-w` and keep it clean.
- Use the simulator for layout and logic. Use a **real FR970** (or the
  simulator's low-power / burn-in settings) before closing any AOD milestone.
- Simulator memory and "Profiler" views are the source of truth for the 128 KB
  budget. Record the peak after each milestone in `ROADMAP.md`.

## Definition of done (per milestone)

- Builds with zero warnings for `fr970`.
- Runs in the simulator in both active and low-power modes without exceptions.
- Every data source handles `null` and "unavailable".
- Peak memory and per-update time recorded and within budget (`REQUIREMENTS.md`).
- Docs updated if behavior or architecture changed.

## Git

- Work on a branch; small commits, one milestone each.
- Do not commit signing keys or `.iq` exports.
- Build artifacts in `bin/` currently show as modified on every build; do not
  mix them into feature commits.
