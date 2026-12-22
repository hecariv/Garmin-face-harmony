# ARCHITECTURE.md

## 1. Current implementation (analysis)

```
first_proyectoApp (AppBase)  ->  getInitialView() -> first_proyectoView (WatchFace)
first_proyectoView.onUpdate(dc):
  drawGradientBackground   24 x fillCircle, per-step color interpolation
  cross                    4 x drawLine (center gap)
  drawTickMarks            12 ticks x 3 fillPolygon (shadow layers), sin/cos per tick
  drawDateAndInfo          temperature (Weather) + date line
  drawNotifAndHour         envelope icon + hour digits
  drawMetrics              steps / floors / active minutes (+ hand-drawn icons)
  drawMinuteAndBattery     minute digits + battery icon/%
```

Everything is immediate-mode drawing in a single `onUpdate`. `onEnterSleep`,
`onExitSleep`, `onShow`, `onHide`, `onLayout` are empty. No settings, no
properties, no permissions, no languages, no buffers.

### 1.1 Findings

| # | Finding | Impact |
|---|---|---|
| 1 | No AOD path: in low power the full gradient, shadowed ticks and bright text are drawn exactly as when active | Burn-in risk, battery drain; fails Garmin AMOLED guidelines |
| 2 | Static geometry (gradient steps, tick polygons, `Math.sin/cos`, polygon arrays) recomputed and re-allocated every update | Wasted CPU and GC pressure; ~36 polygons and 24 circles per frame |
| 3 | `info.steps`, `info.floorsClimbed` used with `.toString()` unchecked | `null` -> exception on devices/states where unavailable |
| 4 | `conditions.temperature` assumed °C, no unit conversion | Wrong for imperial users |
| 5 | Hour always 24h (`clockTime.hour`); no `is24Hour` handling | No 12h mode |
| 6 | Literal Spanish "PASOS"; `languages` empty in manifest | Not localizable |
| 7 | `layout.xml` declares a `TimeLabel` that is never used; `onLayout` doesn't `setLayout` | Dead resource |
| 8 | Hard-coded pixel offsets (`cy/4`, `-34`, `+30`, `0.68`) | Fine for one device; brittle when restructuring |
| 9 | Colors are literals scattered through draw code | No theming possible without refactor |
| 10 | `bin/` (incl. `.prg`, `gen/`, `mir/`) tracked in git | Noisy diffs; should be ignored |
| 11 | `drawTickMarks`/`drawTickRect` are indented at class level inconsistently | Cosmetic |
| 12 | Gradient is gray `0xA0A0A0 -> 0xEDEDED`: a bright, mostly lit AMOLED field | Poor battery on AMOLED; incompatible with AOD rules |

None of this is changed yet. The existing code stays as the baseline until a
milestone replaces a piece.

## 2. Target architecture

Goal: separate **data**, **configuration**, **layout/geometry**, and **drawing**,
with two render modes (`ACTIVE`, `AOD`).

```
App (first_proyectoApp)
 ├─ onSettingsChanged() ─────────────► Config.reload() ─► View.invalidate()
 └─ getInitialView() ─► WatchFaceView
        onLayout(dc)        build Geometry (once), load fonts/sprites
        onUpdate(dc)        mode = sleeping ? AOD : ACTIVE
                            snapshot = DataHub.read(slots)   // one pass
                            Renderer.draw(dc, mode, snapshot, theme, geometry)
        onEnterSleep/ExitSleep   set mode flag, requestUpdate()
```

### 2.1 Modules (one file each under `source/`)

| Module | Responsibility | Notes |
|---|---|---|
| `Config` | Reads `Application.Properties` once into typed fields (theme id, slot assignments, toggles); `reload()` on settings change | Never read properties inside `onUpdate` |
| `Theme` | Immutable palettes (const arrays of ints); `Theme.get(id)` returns active + AOD-dim variants | Palettes are data, not code |
| `Geometry` | All coordinates derived from `dc` size: ring radii, slot anchors, hand lengths, safe area | Computed in `onLayout`; replaces magic offsets |
| `DataHub` | `read(fieldId) -> FieldValue{text, fraction?, state}`; wraps ActivityMonitor, Activity, SensorHistory, Weather, System | Null-safe by construction; returns `state = UNAVAILABLE`, never throws |
| `Complications` adapter | Subscribes to selected complication ids, caches last values | Only for fields that need it; unsubscribes on settings change/hide |
| `Fields` | Registry: field id -> {label res, icon id, reader fn, formatter, goal fn} | Adding a field = one registry entry |
| `Renderer` | `drawActive`, `drawAod`; composes `Background`, `Dial`, `Hands`, `Slots`, `Time` | Pure drawing; no data access |
| `Icons` | Icon drawing via primitives or one small sprite sheet | Keep existing hand-drawn icons as the first set |

The existing view/draw functions migrate into `Renderer`/`Icons` incrementally
(roadmap M1-M3), not by rewrite.

### 2.2 Rendering strategy

- **Static layer** (background, dial ticks, slot frames): render once, cache,
  blit per update. Options (decision D3): (a) bitmap resource per theme,
  (b) `BufferedBitmap` (memory: see L1), (c) keep vector-per-frame but
  precomputed point arrays and fewer primitives. Default plan: **(c) first**,
  measure, then (a) for the gradient only.
- **Dynamic layer**: hands, digital time, field values, progress arcs. Drawn
  every update. Use `setAntiAlias(true)` for hands and arcs.
- **Hands**: polygon with precomputed unit vectors, rotated by lookup of
  sin/cos at the current minute-resolution angle; hour hand angle includes
  minutes.
- **Clipping**: use `setClip`/`clearClip` for any partial redraw (seconds).
- **Update cadence**: system calls `onUpdate` once per minute in low power and
  once per second when awake. Seconds hand/readout only when awake and enabled.
  No timers. `requestUpdate()` only on mode change or data callback.

### 2.3 AOD design rules (AMOLED)

- Black background; no gradient; no filled regions larger than a hand/digit.
- Outline hands and thin ticks; digital time optional and dim.
- Honor `System.getDeviceSettings().requiresBurnInProtection`: apply small
  position offset that changes each minute (pixel shift) ⚠ verify guideline.
- Show: time, date, optionally battery and steps. No weather icon art, no
  progress arcs, no color accents beyond a single dim hue.
- Never request faster updates in AOD.

### 2.4 Configuration

- `resources/settings/properties.xml` (defaults) and `settings.xml` (UI).
- Properties: `ThemeId` (list), `Slot1..SlotN` (list of field ids),
  `ShowSeconds`, `Show24h` override, `AccentColor`, `ShowTicks`.
- Properties are read into `Config` in `onStart` and `onSettingsChanged`.
- Field ids are stable small integers; **never renumber** (saved settings).

### 2.5 Memory plan (128 KB limit)

| Item | Estimate | Note |
|---|---|---|
| Code (all modules) | 30-45 KB | measure after each milestone |
| Config + theme tables | ≤ 3 KB | const arrays |
| Geometry caches (tick/hand points) | ≤ 4 KB | |
| Data snapshot | ≤ 2 KB | reuse objects, don't reallocate |
| Fonts/sprites | ≤ 25 KB | prefer vector fonts |
| Headroom | ≥ 25 KB | N-M1 |

A full 454x454x16 buffer is ≈ 412,232 bytes and **cannot** fit in app memory.

### 2.6 Permissions (declared only when the milestone needs them)

| Permission | Needed for | Milestone |
|---|---|---|
| `SensorHistory` | body battery, stress, SpO2, pressure | M6 |
| `Complications` | Garmin-computed fields | M7 |
| `UserProfile` | resting HR, optional | later |

`Weather` and `ActivityMonitor` need none. Verify against the SDK docs before
each addition.

### 2.7 Testing approach

- Simulator: active, low-power, burn-in, 12h/24h, imperial/metric, weather
  missing, notifications 0/99+, data fields null (use simulator data editor).
- A `Debug` constant flag draws timing and free-memory overlays (excluded from
  release).
- On device: sideload `.prg`, 48 h AOD soak, compare battery vs. stock face.

## 3. Technical limitations

See `REQUIREMENTS.md` §6 (L1-L7). Extra, from this analysis:

- Weather data comes from the phone via Garmin Connect; freshness not controllable.
- Complications values update by callback and some may arrive only a few times
  per hour; do not poll.
- `Math.sin/cos` are float-heavy; use lookup tables for fixed angles.
- Monkey C has no preprocessor; debug flags are runtime constants (small code
  cost) or use `(:debug)` annotations.
- Simulator timing is not device timing; treat budgets as relative.

## 4. Open decisions

| ID | Question | Options | Recommendation |
|---|---|---|---|
| D1 | What does "hybrid" mean visually? | (a) analog hands + digital time in center; (b) analog hands + data ring only; (c) digital time with analog sub-dial | (a) with option to hide digital via setting |
| D2 | Number and placement of data slots | 4 / 6 / 8; ring vs. quadrants | 6 (4 inner + 2 ring), re-evaluate after M4 |
| D3 | Static layer caching | vector precompute / bitmap resource / BufferedBitmap | vector precompute first; measure |
| D4 | Seconds hand in active mode | none / sweep / tick | optional setting, default off (battery) |
| D5 | Digital time font | system numeric / vector font / bitmap font | system vector font first |
| D6 | Complications vs. direct APIs for body battery etc. | Complications (more fields, callbacks, permission) / SensorHistory (history, permission) | direct APIs for v1 fields, Complications for long tail (M7) |
| D7 | Languages to ship | EN only / EN+ES+DE | EN+ES+DE (user is Spanish/German context ⚠ confirm) |
| D8 | `bin/` in git | keep / `.gitignore` + untrack | ignore and untrack in its own commit |
| D9 | App name and launcher icon | keep `first-proyecto` / rename | rename before store submission (changing `id` in manifest is NOT recommended) |
| D10 | Distribution | private sideload / Connect IQ Store | decide before M9 |
| D11 | Pure Harmony TiM feature parity | exact list unknown to this doc | user to provide the list of must-have TiM features ⚠ |
