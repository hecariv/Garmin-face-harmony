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

| # | Finding | Impact | Fixed in |
|---|---|---|---|
| 1 | No AOD path: in low power the full gradient, shadowed ticks and bright text are drawn exactly as when active | Burn-in protection may blank the screen; battery drain | M2 |
| 2 | Static geometry (gradient steps, tick polygons, `Math.sin/cos`, polygon arrays) recomputed and re-allocated every update | Wasted CPU and GC pressure; ~36 polygons and 24 circles per frame | M1 |
| 3 | `info.steps`, `info.floorsClimbed` used with `.toString()` unchecked | `null` -> exception | M3 |
| 4 | `conditions.temperature` assumed °C, no unit conversion | Wrong for imperial users | M3 |
| 5 | Hour always 24h (`clockTime.hour`); no `is24Hour` handling | No 12h mode | M1 (digital time) |
| 6 | Literal Spanish "PASOS"; `languages` empty in manifest | Not localizable | migrated when touched; languages M7 |
| 7 | `layout.xml` declares a `TimeLabel` that is never used; `onLayout` doesn't `setLayout` | Dead resource | M1 |
| 8 | Hard-coded pixel offsets (`cy/4`, `-34`, `+30`, `0.68`) | Brittle when restructuring | M1 |
| 9 | Colors are literals scattered through draw code | No theming possible without refactor | M1 (palette constants), M4 (themes) |
| 10 | `bin/` (incl. `.prg`, `gen/`, `mir/`) tracked in git | Noisy diffs | M0 |
| 11 | `drawTickMarks`/`drawTickRect` are indented at class level inconsistently | Cosmetic | M1 |
| 12 | Gradient is gray `0xA0A0A0 -> 0xEDEDED`: a bright, mostly lit AMOLED field | Poor battery on AMOLED; incompatible with AOD rules | M1 |

Status after PR 1 (M0-M2): findings 1, 2, 5, 7, 8, 10, 11 and 12 are fixed;
9 is fixed with palette constants (themes in M4); 3 and 4 are fixed for the
existing metrics by the null-safe `Metrics` readers (full registry in M3);
6 is fixed for "PASOS" (replaced by an icon); languages remain M7.

## 2. Target architecture

Goal: separate **data**, **configuration**, **geometry** and **drawing**, with
two render modes (`ACTIVE`, `AOD`). Keep the module count small: a module
exists only if it owns state or is shared by more than one caller.

```
App (first_proyectoApp)
 ├─ onStart / onSettingsChanged ─► Config.load() ─► Fields.resubscribe() ─► requestUpdate()
 ├─ getInitialView() ─► [FaceView, FaceDelegate]
 └─ getSettingsView() ─► [SettingsMenu, SettingsMenuDelegate]   (writes Properties, then Config.load())

FaceView
  onLayout(dc)        Geometry.build(dc)  (once; tick/hand unit vectors, slot anchors)
  onUpdate(dc)        mode = sleeping ? AOD : ACTIVE
                      Fields.read(slot) for each visible slot
                      Renderer.draw(dc, mode, theme, geometry)
  onEnterSleep/ExitSleep   set mode flag, requestUpdate()
FaceDelegate
  onPress(evt)        hit-test Complication-backed slots -> Complications.exitTo
```

### 2.1 Modules (one file each under `source/`)

| Module | Responsibility | Notes |
|---|---|---|
| `Config` | Loads `Application.Properties` into typed fields (theme, 6 slot ids, toggles). **The only place values are validated and clamped**, whatever wrote them (mobile settings, on-device menu, defaults) | Never read properties inside `onUpdate` |
| `Theme` | Palettes as constant arrays; active + AOD-dim variant per theme | Data, not code |
| `Geometry` | Coordinates derived from `dc` size: ring radii, slot anchors, hand shapes, safe area | Built in `onLayout`; replaces magic offsets |
| `Fields` | Registry `fieldId -> {label res, icon, source, formatter, goal}` plus null-safe readers. `source` is direct API or Complication (D6). Holds the Complication subscription list and the last value per id | Returns text `--` / state `UNAVAILABLE`, never throws. Adding a field is one entry. PR 1 ships its seed, `Metrics.mc` (six null-safe readers); M3 grows it into `Fields` |
| `Renderer` | `drawActive`, `drawAod`: background, dial, hands, slots, digital time, icons | Pure drawing, no data access. Existing draw functions migrate here |
| `SettingsMenu` (M6) | `Menu2` views for `getSettingsView()`; writes `Properties.setValue`, then calls `Config.load()` | Holds no validation of its own |
| `FaceDelegate` (M6) | `WatchFaceDelegate.onPress` hold-to-launch | Optional feature (F-C6) |

### 2.2 Rendering strategy (D3)

- **Default: precomputed vector geometry.** Tick polygons, hand outlines and
  sin/cos lookup tables are built once in `onLayout`; `onUpdate` only rotates
  and draws. No `Math.sin/cos` for static geometry in `onUpdate`.
- **Static dial layer (in use since the first reference variant, D11):** the
  shaded face (40-step offset-circle shadow ramp), rim, crosshair, hour bars and
  their drop shadows are rendered once into a pool-backed buffer
  (`Graphics.createBufferedBitmap`, 454x454 at 16 bpp, about 412 KB) and
  blitted each frame; drawing them directly cost about 0.8 s per frame in the
  simulator. Because the pool can evict the buffer, `layer()` checks the
  reference and re-renders on loss; if the pool cannot hold it, the dial is
  drawn directly. Each preset change invalidates the buffer. The buffer is kept
  through low-power mode (AOD never draws it; the system may reclaim it).
  The shadow ramp's smoothness is limited by the display's 16-bit color (about
  30 distinct steps over the ramp), not by the step count.
- **Dynamic layer**: hands, digital time, field values, progress arcs, drawn
  every update with `setAntiAlias(true)` for hands and arcs.
- **Seconds hand (D4)**: high-power only, off by default. AMOLED devices get
  no `onPartialUpdate`, so it is drawn in the full high-power `onUpdate`;
  `setClip` brings nothing here (N-P3 revised).
- **Update cadence**: the system calls `onUpdate` once per minute in AOD and
  every second while awake. No timers. `requestUpdate()` only on mode change,
  settings change or Complication callback.

### 2.3 AOD design rules (AMOLED)

Verified limits are in §3. Design rules that follow from them:

- Black background; no gradient; no filled region larger than a hand or digit.
- Thin outline hands and a thin vector font. Avoid large white or blue areas;
  prefer light gray.
- When `requiresBurnInProtection` is true, shift the whole AOD composition by
  up to 4 px per minute (precomputed offset cycle) and avoid static elements
  such as a fixed hand hub or a full tick ring.
- Content: time, date and at most 2 fields (e.g. battery and one slot), per
  F-A5. No weather art, no progress arcs, one dim hue.
- Never request faster updates in AOD. Every drawing function states what it
  does in AOD (AGENTS.md rule 6).

### 2.4 Configuration

- Single source of truth: application properties (`properties.xml` defaults).
  Settings are written by one of three paths, all ending in `Config.load()`:
  1. Mobile settings (`settings.xml`) through Garmin Connect / Express:
     available only for store or beta-app installs.
  2. On-device menu (`getSettingsView()`, from the system Watch Face menu):
     available for sideloaded builds; primary path while distribution is private.
  3. Simulator: *File > Edit Persistent Storage > Edit Application.Properties*.
- Native watch face editor (`WatchFaceConfig`, API 5.1, fr970 supported): its
  data slots are Complication types and its colors are system pickers. It is
  evaluated in M6 as an addition, not a replacement (§5 Q1).
- Properties: `ThemeId`, `Slot1..Slot6` (field ids), `ShowSeconds`,
  `ShowAnalog`, `ShowDigital`, `AccentColor`, `TickStyle`.
- Field ids are stable small integers; **never renumber** (saved settings).

### 2.5 Memory plan

Heap (131,072 B):

| Item | Provisional estimate | Note |
|---|---|---|
| Code (all modules) | 30-45 KB | measure after each milestone |
| Config + theme tables | ≤ 3 KB | constant arrays |
| Geometry caches (tick/hand points, sin/cos table) | ≤ 4 KB | |
| Field values + Complication cache | ≤ 3 KB | reuse objects |
| Settings menu (only while open) | ≤ 8 KB | not resident during normal face rendering |
| Headroom | ≥ 25 KB | N-M1 |

Graphics pool (3 MiB, shared, system managed): vector fonts, any icons, and
the optional static-layer buffer (≈ 412 KB for full screen at 16 bpp). Record
peak use (N-M2); do not assume residency.

### 2.6 Permissions

Declared only in the milestone that needs them, with the reason recorded here
(AGENTS.md rule 8). Ids are from SDK `bin/projectInfo.xml`.

| Permission id | Needed for | Milestone |
|---|---|---|
| `SensorHistory` | body battery (left-top field of the first reference variant, declared in PR 1); stress (F-D2); SpO2, pressure, elevation, temperature history (F-D3) | PR 1 (body battery), M3 (rest) |
| `ComplicationSubscriber` | training status, recovery time, sleep score, VO2 max, race predictor, calendar (F-D3); hold-to-launch | M5 |
| `UserProfile` | resting HR (optional) | only if a field needs it |

`ActivityMonitor` (incl. `getHeartRateHistory`), `Activity`, `Weather` and
`System` need no permission.

### 2.7 Testing approach

- Simulator: active, low-power, Screen Heat Map (lit % and luminance),
  12h/24h, imperial/metric, weather missing, notifications 0/99+, every field
  null (simulator data editors), Complications data, settings editor.
- Profiler and memory views for N-M1, N-M2, N-P1-N-P3.
- A `(:debug)`-annotated overlay may draw timing and free memory; it is
  excluded from release builds.
- Device: sideload `.prg`, on-device settings, 48 h AOD soak, battery versus a
  stock face.

## 3. Technical limitations (verified)

Verified on 2026-12-22 against the installed SDK 9.2.0 documentation (Garmin's
official docs shipped in `doc/`) and the fr970 device files.

| Topic | Verified fact | Source | Correction to earlier draft |
|---|---|---|---|
| AOD limit | Always-on: update once per minute, use **< 10% of the screen's pixels**; since Venu 2 the rule is **< 10% of the screen's luminance**. Original Venu also blanked any pixel lit > 3 min | UX Guidelines > Watch Faces; FAQ "How do I make a watch face for AMOLED products" | "≲ 10-15%" was wrong; the limit is 10%. Both measures are checked |
| Burn-in, device-specific | Protection is active only for a watch face in the foreground in sleep mode. `DeviceSettings.requiresBurnInProtection` tells whether it is enforced; `System.getDisplayMode()` gives high power / low power / off. Guideline: move static elements up to 4 px per minute, thin fonts, minimal static elements. fr970: `screenProtectionSupport: true` | same; `simulator.json` | Pixel shift is a guideline, applied when the flag is true |
| Graphics pool | Since API 4.0 bitmaps and fonts load into a graphics pool separate from the app heap and return `ResourceReference`s; the pool caches, unloads and reloads on its own. `createBufferedBitmap` (API 4.0) also allocates there. Pool allocation failure throws (API 5.0+). fr970 pool: 3,145,728 B | Core Topics > Graphics; `simulator.json` | Earlier draft said a full-screen buffer "cannot fit"; it can fit the pool but is evictable |
| WatchFaceDelegate on fr970 | `onPress` (touch-and-hold, API 4.2) available on fr970, used for hold-to-launch via `Complications.exitTo`. `onTap`, `setSelectedComplication`, `getComplicationDrawable`, `onWatchFaceConfigEdited` (API 5.1) available on fr970 but **only in watch face configuration mode**. `onPowerBudgetExceeded` relates to `onPartialUpdate` (not used on AMOLED) | `Toybox.WatchUi.WatchFaceDelegate`; Core Topics > Complications | "No reliable touch" was too strong: hold-to-launch is possible |
| On-device configuration | Watch faces cannot take input on the face, but `AppBase.getSettingsView()` (API 3.2, fr970 supported) provides a settings view from the system Watch Face menu. The native editor (`WatchFaceConfig`, API 5.1, fr970 supported) lets users save up to 4 configurations with style, complication data, data color and accent color | Core Topics > Properties and App Settings; Editing Watch Faces On Device | Earlier draft said customization is phone-only |
| Settings and sideloading | Mobile settings are edited in the Connect IQ Store app, Garmin Connect or Garmin Express. The Beta Apps page states settings testing in Garmin Connect requires uploading a beta app (separate app id) and downloading it from the store; a sideloaded `.prg` gets its defaults. SDK 7.4.3+ is required to sideload to newer devices | Core Topics > Beta Apps, Properties and App Settings; Readme > History 8.2.0 | New: on-device settings are required for private use |
| Metric APIs and permissions | See `REQUIREMENTS.md` §4.2. Permission for Complications is `ComplicationSubscriber`; `ActivityMonitor.getHeartRateHistory` needs none; `Weather` (API 3.2) needs none; `Weather.getSunrise/getSunset` need API 3.3 and a location. All listed symbols are present in `fr970.api.debug.xml` | Toybox module pages; `projectInfo.xml`; API file | Earlier draft listed the permission as `Complications` and HR history as needing `SensorHistory` |

Other limitations:

- Weather and many Complications depend on phone sync; freshness is not
  controllable. Complication callbacks may arrive only a few times per hour; do
  not poll.
- Complication subscriptions end when the app stops and must be redone in
  `onStart`; `subscribeToUpdates` can throw on too many subscriptions or an
  unknown id. Native Complication units are metric; the subscriber converts.
- When wheelchair mode is on, steps and floors Complications are replaced by
  wheelchair pushes.
- Monkey C has no preprocessor; use `(:debug)` / `(:release)` annotations.
- Simulator timing is not device timing; budgets marked (P) are relative.

## 4. Decisions (resolved 2026-12-22)

| ID | Question | Decision | Consequence |
|---|---|---|---|
| D1 | What "hybrid" means visually | Analog hands plus digital time, each can be hidden by setting (not both) | F-T2, F-T6; M1 |
| D2 | Number of data slots | 6 configurable slots initially; placement set by the M1 design | F-D1; M3 |
| D3 | Static layer caching | Precomputed vector geometry; a pool-backed buffer only if profiling justifies it | §2.2; M1, M2 |
| D4 | Seconds hand | Optional, off by default, high-power only | F-T4; M2 |
| D5 | Digital time font | System vector fonts initially | F-V4 |
| D6 | Complications vs. direct APIs | Direct APIs where they exist without extra cost; Complications where no direct API exists or the Complication is the better source; chosen per field | F-D7; M3, M5 |
| D7 | Languages | English, Spanish, German | F-L1; M7 |
| D8 | `bin/` in git | Ignore and untrack during M0, in its own commit | M0 |
| D9 | App name and launcher icon | Original name and icon before any release; keep the manifest `id` | M7 |
| D10 | Distribution | Private sideloading initially; store release optional. A store beta app may be used to test mobile settings | F-C1, F-C7; M6, M7 |
| D11 | Pure Harmony TiM coverage | Functional coverage (hybrid dial, configurable data fields, color presets, AOD, on-device and phone configuration) and, since 2026-12-22, a faithful reproduction of its visual design under authorization from the original developer as reported by the owner. Reference: the five official store preview images, measured at 454 px. Implementation: one shared renderer, presets as data (`Theme.mc`); primitives and system fonts only, no extracted or traced artwork; other assets only if supplied by the developer. Own app name and icon (D9). Variants are added one at a time, each after visual approval of the previous one. Supersedes the earlier "original visual identity" decision | F-V1; all milestones |

## 5. Open questions (to settle inside their milestone)

| ID | Question | Settled in |
|---|---|---|
| Q1 | Support the native `WatchFaceConfig` editor in addition to `getSettingsView()`? Depends on how well 6 slots map to its Complication-typed data slots | M6 (spike first) |
| Q2 | Is a pool-backed static-layer buffer worth it? | **Reopened and settled: yes.** With the original dial, no (22-109 ms). The reference design's smooth shadow ramp (40 large anti-aliased fills) cost ~0.8 s per frame in the simulator; the buffer brings active frames to a median of 121 ms (target 150). Eviction is handled by `layer()` |
| Q3 | Final provisional-target values (N-M1, N-P1-N-P3, N-B2) | **Settled in M2** for N-M1, N-P1-N-P3 (`REQUIREMENTS.md` §5); N-B2 on device in PR 3 |
