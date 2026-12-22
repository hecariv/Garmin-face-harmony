# REQUIREMENTS.md

Status key: **MUST** (v1), **SHOULD** (v1 if time allows), **COULD** (later).
**(P)** marks a provisional target: it is not a published Garmin limit and is
confirmed or revised from measurements (baseline in M0, profiling in M2).
Every decision referenced as D1-D11 is resolved in `ARCHITECTURE.md` §4.
Sources: the installed Connect IQ SDK 9.2.0 documentation and the fr970 device
files (`compiler.json`, `simulator.json`, `fr970.api.debug.xml`). See
`ARCHITECTURE.md` §3 for the evidence.

## 1. Product

A polished **hybrid watch face** for Forerunner 970: analog hands and a digital
readout together, with user-selectable data fields and color themes. Functional
reference: Pure Harmony TiM (rich, configurable data on a hybrid dial). Its
visual design is reproduced under the owner-reported authorization of the
original developer (D11); the name and icon remain the app's own (D9).

## 2. Target hardware

| Property | Value | Source |
|---|---|---|
| Screen | 454x454 round AMOLED, 16 bpp, 326 ppi | `compiler.json`, `simulator.json` |
| API level / CIQ | 6.0 group; manifest `minApiLevel="6.0.2"` | `compiler.json`, `manifest.xml` |
| Watch-face app memory (heap) | 131,072 bytes (code, data, stack, objects) | `compiler.json` `appTypes` |
| Graphics resource pool | 3,145,728 bytes, separate from the heap, shared and managed by the system (API 4.0+) | `simulator.json` |
| Alpha blending / enhanced graphics | supported (anti-aliasing, vector fonts, `drawRadialText`) | `compiler.json` |
| Input | touchscreen plus 5 buttons | `simulator.json` |
| Burn-in protection | `screenProtectionSupport: true`; `DeviceSettings.requiresBurnInProtection` and `System.getDisplayMode()` available | `simulator.json`, API file |
| Image formats | yuv, jpg, png | `compiler.json` |
| Max .prg file space | 64 MiB | `compiler.json` |
| Screen rotation | none | `compiler.json` |

## 3. Current state (baseline, preserved)

Digital-only face: radial gray gradient (24 `fillCircle`s), 12 shaded hour ticks,
a gapped cross, temperature, date line, notification envelope, hour/minute
stacked digits, steps/floors/active-minutes rows, battery %. No settings, no
AOD handling, no 12h mode, no unit handling. Known defects are listed in
`ARCHITECTURE.md` §1.1. The baseline keeps working until a milestone replaces
the piece it touches.

## 4. Functional requirements

### 4.1 Time and date
- F-T1 MUST show time; honor `DeviceSettings.is24Hour` (12h with no leading zero).
- F-T2 MUST show analog hour and minute hands (D1).
- F-T3 MUST show weekday and day-of-month, localized by the system.
- F-T4 SHOULD offer an optional seconds hand, shown only in high-power mode
  and never in AOD; off by default (D4).
- F-T5 COULD show a second time zone or week number.
- F-T6 MUST let the user hide the analog hands or the digital time (not both);
  default shows both (D1).

### 4.2 Data sources (verified against the fr970 API, SDK 9.2.0)

Manifest permission ids below are the exact ids from the SDK's
`bin/projectInfo.xml` watch-face permission map.

| Metric | API | Manifest permission | Notes |
|---|---|---|---|
| Steps, step goal, floors, calories, distance, active/intensity minutes (day/week), move bar, time to recovery, respiration rate | `ActivityMonitor.getInfo()` | none | every field nullable; check `has` before reading newer fields |
| Heart rate (live) | `Activity.getActivityInfo().currentHeartRate` | none | may be `null`; not continuous in AOD |
| Heart rate (recent) | `ActivityMonitor.getHeartRateHistory()` | none | last valid sample; show its age |
| Body Battery, stress, SpO2, temperature, pressure, elevation history | `SensorHistory.get*History()` | `SensorHistory` | fr970 sample intervals: body battery and stress 180 s, SpO2 3600 s, pressure/elevation/temperature 120 s |
| Battery %, days remaining, charging | `System.getSystemStats()` | none | `batteryInDays` present on fr970 |
| Notifications, phone connected, DND, 24h, units | `System.getDeviceSettings()` | none | |
| Current weather, hourly and daily forecast | `Weather.getCurrentConditions()`, `getHourlyForecast()`, `getDailyForecast()` | none | needs phone sync; any field may be `null`; temperature is °C, convert per `temperatureUnits` |
| Sunrise / sunset | `Weather.getSunrise()` / `getSunset()` (API 3.3) | none | needs a location (from current conditions) and a moment; `null` without a location |
| Garmin-computed values (training status, recovery time, sleep score, VO2 max run/bike, race predictors, calendar events, respiration, high/low temperature, etc.) | `Toybox.Complications` (API 4.2) | `ComplicationSubscriber` | values arrive by callback after `subscribeToUpdates`; subscriptions end when the app stops |
| Resting HR, profile | `UserProfile.getProfile()` | `UserProfile` | optional |

- F-D1 MUST support **6 user-assignable data slots** (D2).
- F-D2 MUST offer at least these field types in v1: steps, steps goal %,
  floors, active minutes, calories, heart rate, body battery, stress, battery %,
  weather (temp + condition), notification count, sunrise/sunset next event.
- F-D3 SHOULD add: SpO2, training status / recovery time / sleep score (via
  Complications), pressure/altitude, phone/DND indicators, distance, VO2 max,
  race predictor, calendar event.
- F-D4 MUST render "no data" distinctly (e.g. `--`) and never crash.
- F-D5 MUST format units per device settings (°C/°F, km/mi, 12/24h).
- F-D6 SHOULD show progress (arc or bar) for goal-based fields.
- F-D7 MUST read each field from the direct API when one exists without an
  extra permission, and from Complications only for values that have no direct
  API or where the Complication is the better source (D6). The choice is
  per field and recorded in the field registry.

### 4.3 Customization
- F-C1 MUST define all user settings as app properties with a mobile settings
  UI (`resources/settings/properties.xml` + `settings.xml`). Mobile settings
  appear in Garmin Connect / Garmin Express only when the app is installed
  from the Connect IQ Store or as a store **beta app**, not for a sideloaded
  `.prg` (D10, `ARCHITECTURE.md` §3).
- F-C2 MUST support **≥ 6 color themes** (each: background, primary, secondary,
  accent, hand color, dim/AOD color). Palettes follow the reference presets
  (D11).
- F-C3 SHOULD support an accent color override.
- F-C4 MUST apply setting changes live (`onSettingsChanged()` for mobile
  settings, the menu's own callbacks for on-device settings) without restart.
- F-C5 SHOULD allow toggling: seconds hand, ticks style, battery warning color,
  analog/digital visibility (F-T6).
- F-C6 COULD offer touch-and-hold on a Complication-backed slot to launch the
  related app (`WatchFaceDelegate.onPress` + `Complications.exitTo`). There is
  no tap-to-page on the face itself: `onTap` fires only in the native editor's
  configuration mode. Every feature MUST remain usable without touch.
- F-C7 MUST provide an on-device settings menu (`AppBase.getSettingsView()`,
  reached from the system Watch Face menu) covering at least theme, the
  6 slots and the toggles in F-C5, because private sideloading has no mobile
  settings (D10).
- F-C8 COULD support the native on-device watch face editor
  (`WatchFaceConfig`, API 5.1, supported on fr970): styles, complication data
  slots, data color and accent color.

### 4.4 Always-on display (AOD) and low power
- F-A1 MUST implement a dedicated low-power render path (`onEnterSleep` /
  `onExitSleep`, `System.getDisplayMode()`), not the active path unchanged.
- F-A2 MUST stay under the documented AMOLED always-on limits: **less than 10%
  of the screen lit and less than 10% of the screen's luminance**, measured with
  the simulator's *Screen Heat Map* (peak pixel usage and luminance-based
  burn-in detection). Mostly black, thin strokes, no large filled areas.
- F-A3 MUST update at most once per minute in AOD; no seconds. Do not rely on
  `onPartialUpdate` (not permitted for AOD on AMOLED).
- F-A4 MUST honor `DeviceSettings.requiresBurnInProtection`: when true, shift
  static elements by up to 4 px each minute and minimize static elements
  (e.g. no fixed hand hub, no static tick ring in AOD).
- F-A5 SHOULD show only time, date and 1-2 critical fields in AOD.
- F-A6 MUST draw the gradient/background **only** in the active path.
- F-A7 MUST keep the face visible in AOD (users may disable the wake gesture).

### 4.5 Visual design
- F-V1 MUST reproduce the authorized reference design (D11): each preset is
  compared with its official preview at 454 px before approval; no artwork is
  extracted or traced from the previews.
- F-V2 MUST remain legible in direct sun on AMOLED (contrast ≥ 4.5:1 for text).
- F-V3 MUST keep data inside the round safe area (nothing within ~6% of the
  bezel except ticks).
- F-V4 MUST use anti-aliased system vector fonts (`Graphics.getVectorFont`)
  for the digital time in v1; bitmap fonts only if profiling or legibility
  requires them (D5).

### 4.6 Localization
- F-L1 MUST ship English, Spanish and German (`resources-spa`, `resources-deu`;
  manifest `languages`) (D7).

## 5. Non-functional requirements

| ID | Requirement | Target |
|---|---|---|
| N-M1 | Peak heap memory | ≤ 100 KB of 131,072 B (≥ 20% headroom) (P) |
| N-M2 | Graphics pool use | no pool allocation failures in the simulator; record peak (P) |
| N-P1 | Active `onUpdate` time | ≤ 150 ms in the simulator profiler (P); no published limit |
| N-P2 | AOD `onUpdate` time | ≤ 40 ms (P) |
| N-P3 | Seconds-hand update (when enabled) | revised in M2: AMOLED has no `onPartialUpdate`, so the seconds hand is drawn in the regular high-power `onUpdate` and falls under N-P1 (measured 81-96 ms) |
| N-B1 | No continuous timers/loops; draw only in `onUpdate` | enforced |
| N-B2 | AOD battery cost | ≤ stock-face drain + 10% over 24 h on device (P) |
| N-A1 | AOD lit pixels and luminance | each < 10% at peak (documented limit, not provisional) |
| N-R1 | Zero exceptions across the null/unavailable data matrix | required |
| N-L1 | All user-visible text is a string resource | required |
| N-Q1 | Builds with zero compiler warnings (`-w`) | required |

Provisional targets are re-evaluated once, at the end of M2, from measured
numbers; the result is recorded in `ROADMAP.md`. End of M2 (2026-12-22,
simulator, first reference variant): N-M1 met (37.3 KB peak), N-P1 met
(median 121 ms, p95 168 ms; a few frames reach ~200 ms), N-P2 met at the 95th
percentile (median 12 ms, p95 14 ms; 2 of 1,446 frames over 40 ms), N-P3
revised (above), N-A1 met (1.48% peak luminance over 24 h, 3.41% lit). The
targets stay as written; N-B2 and on-device timing are measured in PR 3.

## 6. Technical limitations (summary; detail in ARCHITECTURE.md §3)

- L1 128 KB heap for code and objects. Bitmaps, fonts and `BufferedBitmap`s
  created with `Graphics.createBufferedBitmap` live in the separate 3 MiB
  graphics pool, which is shared and evicts or reloads resources on its own;
  allocation fails (exception) when it is exhausted. A 454x454x16 bpp buffer
  (≈ 412 KB) therefore fits the pool in principle but is never guaranteed to
  stay resident.
- L2 No per-second partial updates on AMOLED in AOD; the AOD frame is drawn
  once per minute.
- L3 Interaction on the face is limited to touch-and-hold (`onPress`). Tap
  events and the native editor callbacks exist only in configuration mode.
  On-device configuration goes through `getSettingsView()` or `WatchFaceConfig`.
- L4 Weather and many Complications depend on phone sync and may be stale.
- L5 Live heart rate in AOD is not guaranteed; show last known value with age.
- L6 `SensorHistory`, `ComplicationSubscriber` and `UserProfile` permissions
  are shown to the user at install.
- L7 Mobile settings need a store or beta-app install; sideloaded builds use
  defaults plus on-device settings.

## 7. Acceptance for v1

All MUST items implemented; milestones M0-M7 done; N-A1, N-R1, N-L1, N-Q1 met;
provisional targets met or explicitly revised with measurements; AOD verified on
a physical FR970 for at least 48 h; no crashes in the null/unavailable matrix.
