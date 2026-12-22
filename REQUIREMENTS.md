# REQUIREMENTS.md

Status key: **MUST** (v1), **SHOULD** (v1 if time allows), **COULD** (later).
Items marked ⚠ depend on an open decision or an unverified assumption
(see `ARCHITECTURE.md`, "Open decisions").

## 1. Product

A polished **hybrid watch face** for Forerunner 970: analog hands and a digital
readout together, with user-selectable data fields and color themes. Functional
inspiration: Pure Harmony TiM (rich, configurable data on a hybrid dial).
Visual identity is original.

## 2. Target hardware

| Property | Value (from fr970 `compiler.json`) |
|---|---|
| Screen | 454x454 round AMOLED, 16 bpp |
| API level / CIQ | 6.0 group, firmware CIQ 6.0.2 |
| Watch-face memory | 131,072 bytes |
| Alpha blending / enhanced graphics | supported (anti-aliasing, vector fonts, `drawRadialText`) |
| Image formats | yuv, jpg, png |
| Max .prg file space | 64 MiB |
| Screen rotation | none |

## 3. Current state (baseline, preserved)

Digital-only face: radial gray gradient (24 `fillCircle`s), 12 shaded hour ticks,
a gapped cross, temperature, date line, notification envelope, hour/minute
stacked digits, steps/floors/active-minutes rows, battery %. No settings, no
AOD handling, no 12h mode, no unit handling. Known defects are listed in
`ARCHITECTURE.md` §1.1.

## 4. Functional requirements

### 4.1 Time and date
- F-T1 MUST show time; honor `DeviceSettings.is24Hour` (12h with no leading zero).
- F-T2 MUST show analog hour and minute hands. ⚠ (hybrid layout: D1)
- F-T3 MUST show weekday and day-of-month, localized by the system.
- F-T4 SHOULD show seconds only while the face is awake (high power), never in
  AOD. ⚠ (D4)
- F-T5 COULD show a second time zone or week number.

### 4.2 Data sources (what the platform offers on FR970)

| Metric | API | Permission | Notes |
|---|---|---|---|
| Steps, step goal, floors, calories, distance, active minutes (day/week), move bar | `ActivityMonitor.getInfo()` | none | all fields nullable; floors/dist may be device-gated |
| Heart rate (live) | `Activity.getActivityInfo().currentHeartRate`, or `ActivityMonitor.getHeartRateHistory` | `SensorHistory` for history only | live HR is not continuous in AOD; use last sample |
| Body Battery, stress, SpO2, temperature, pressure, elevation history | `SensorHistory.get*History` | `SensorHistory` | `getBodyBatteryHistory`, `getStressHistory`, `getOxygenSaturationHistory` present in fr970 API |
| Battery %, days remaining, charging | `System.getSystemStats()` | none | `batteryInDays` where supported |
| Notifications, phone connected, DND, 24h | `System.getDeviceSettings()` | none | |
| Current weather, hourly and daily forecast, sunrise/sunset | `Toybox.Weather` | none | needs phone sync; `conditions` may be `null`; temperature is always °C and must be converted per `DeviceSettings.temperatureUnits` |
| Complications (Garmin-computed values: body battery, training status, recovery time, sleep score, VO2, race predictor, solar, respiration, calendar, sunrise/sunset, etc.) | `Toybox.Complications` | `Complications` | subscribe via `subscribeToUpdates`; values arrive by callback, not polled |
| User resting HR, profile | `UserProfile.getProfile()` | `UserProfile` | |

- F-D1 MUST support at least **6 user-assignable data slots** (final count: D2).
- F-D2 MUST offer at least these field types in v1: steps, steps goal %,
  floors, active minutes, calories, heart rate, body battery, stress, battery %,
  weather (temp + condition), notification count, sunrise/sunset next event.
- F-D3 SHOULD add: SpO2, training status / recovery time / sleep score (via
  Complications), pressure/altitude, sunrise/sunset, phone/DND indicators.
- F-D4 MUST render "no data" distinctly (e.g. `--`) and never crash.
- F-D5 MUST format units per device settings (°C/°F, km/mi, 12/24h).
- F-D6 SHOULD show progress (arc or bar) for goal-based fields.

### 4.3 Customization
- F-C1 MUST expose settings via Garmin Connect app / Connect IQ Store
  (`resources/settings/settings.xml` + `properties.xml`).
- F-C2 MUST support **≥ 6 color themes** (each: background, primary, secondary,
  accent, hand color, dim/AOD color). Original palettes only.
- F-C3 SHOULD support an accent color override.
- F-C4 MUST apply setting changes live via `onSettingsChanged()` without restart.
- F-C5 SHOULD allow toggling: seconds hand, ticks style, battery warning color.
- F-C6 COULD allow tap-free "alternate page" of fields. ⚠ watch faces get no
  touch input on most devices (§6, L3).

### 4.4 Always-on display (AOD) and low power
- F-A1 MUST implement a dedicated low-power render path (`onEnterSleep` /
  `onExitSleep`), not the active path unchanged.
- F-A2 MUST obey AMOLED burn-in rules: mostly black, thin outlines, no large
  filled areas, lit pixels ≲ 10-15% ⚠ (verify exact current Garmin guideline),
  content shifted or limited to avoid static high-brightness pixels.
- F-A3 MUST update at most once per minute in AOD; no seconds.
- F-A4 MUST honor `requiresBurnInProtection` (present in the fr970 API).
- F-A5 SHOULD show only time, date and 1-2 critical fields in AOD.
- F-A6 MUST draw the gradient/background **only** in the active path.

### 4.5 Visual design
- F-V1 MUST be original; Pure Harmony TiM is a functional reference only.
- F-V2 MUST remain legible in direct sun on AMOLED (contrast ≥ 4.5:1 for text).
- F-V3 MUST keep data inside the round safe area (corner-clipping: nothing
  within ~6% of the bezel except ticks).
- F-V4 SHOULD use anti-aliased vector fonts or pre-rendered bitmap fonts for
  the digital time. ⚠ (D5)

## 5. Non-functional requirements

| ID | Requirement | Budget (initial, to be validated in simulator) |
|---|---|---|
| N-M1 | Peak memory | ≤ 100 KB of the 128 KB limit (≥ 20% headroom) |
| N-P1 | Active `onUpdate` time | ≤ 150 ms ⚠ measure, no hard published number |
| N-P2 | AOD `onUpdate` time | ≤ 40 ms |
| N-B1 | No continuous timers/loops; draw only in `onUpdate` | enforced |
| N-B2 | AOD battery cost | target: no measurable drop vs. a stock face over 24 h ⚠ needs device test |
| N-R1 | Zero exceptions across null/unavailable data matrix | required |
| N-L1 | All user-visible text is a string resource | required |
| N-Q1 | Builds with zero compiler warnings | required |

## 6. Technical limitations (summary; detail in ARCHITECTURE.md §3)

- L1 128 KB memory: a full 454x454 16-bit buffer is ≈ 412 KB. Do not plan on a
  full-screen back buffer in app memory. ⚠ confirm whether `BufferedBitmap`
  uses the separate graphics pool on this device.
- L2 No per-second updates on AMOLED in low power; `onPartialUpdate` is for
  MIP-display devices and must not be relied upon here.
- L3 Watch faces have no reliable tap/touch handling; customization is via
  phone settings, not on-watch.
- L4 Weather and many Complications depend on phone sync and may be stale.
- L5 Live heart rate in AOD is not guaranteed; show last known value with age.
- L6 Complications and SensorHistory require permissions shown to the user in
  the store listing.
- L7 Third-party fonts and large bitmaps count against memory; prefer vector
  fonts and small sprite sheets.

## 7. Acceptance for v1

All MUST items implemented; all roadmap milestones M0-M10 done; memory and
timing budgets met on the simulator; AOD verified on a physical FR970 for at
least 48 h; no crashes in the null/unavailable matrix.
