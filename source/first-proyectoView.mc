import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.Math;

// Hybrid watch face: analog hands over a digital time, date and six data
// slots on a black AMOLED dial. Two render paths:
//   ACTIVE  full dial (drawActive)
//   AOD     dedicated low-power frame (drawAod): black, thin outlines,
//           time + date + battery only, burn-in shift. See ARCHITECTURE §2.3.
class first_proyectoView extends WatchUi.WatchFace {

    // --- Visibility constants until M4 turns them into settings (D1, D4) ---
    const SHOW_ANALOG = true;
    const SHOW_DIGITAL = true;
    const SHOW_SECONDS = false;  // off by default, never drawn in AOD

    // --- Palette (original "graphite and ember"; M4 makes it a theme) ---
    const C_BG = 0x000000;
    const C_TEXT = 0xF2F2F2;     // 19.6:1 on black
    const C_SECOND = 0xA3ABB5;   // icons, date, labels: 8.9:1
    const C_DIM = 0x4A5058;      // minute ticks, ring (decorative, not text)
    const C_RING = 0x1C2026;
    const C_ACCENT = 0xFF7A1F;   // ember orange: 8.0:1
    const C_HAND = 0xF5F5F5;
    const C_WARN = 0xFF453A;
    const C_AOD = 0x8C8C8C;      // single dim hue for AOD
    const C_AOD_DIM = 0x505050;

    // Default slot assignment: the metrics the original face displayed.
    // Order matches Geometry.slots: top, left, right, lower left,
    // lower right, bottom.
    const SLOT_FIELDS = [
        Metrics.F_TEMPERATURE, Metrics.F_STEPS, Metrics.F_BATTERY,
        Metrics.F_FLOORS, Metrics.F_ACTIVE_MIN, Metrics.F_NOTIFICATIONS
    ];

    private var _geo as Geometry;
    private var _sleeping as Boolean = false;
    private var _lastHandMin as Number = -1;
    private var _lastHandAod as Boolean = false;

    // Fonts are loaded once in onLayout; vector fonts live in the graphics
    // pool. Each falls back to a system font if the face is missing.
    private var _fTime as FontType = Graphics.FONT_NUMBER_HOT;
    private var _fTimeAod as FontType = Graphics.FONT_NUMBER_HOT;
    private var _fValue as FontType = Graphics.FONT_SMALL;
    private var _fDate as FontType = Graphics.FONT_TINY;
    private var _fSmall as FontType = Graphics.FONT_XTINY;

    function initialize() {
        WatchFace.initialize();
        _geo = new Geometry();
    }

    function onLayout(dc as Dc) as Void {
        _geo.build(dc.getWidth(), dc.getHeight());
        _fTime = loadFont("RobotoCondensedBold", 92, Graphics.FONT_NUMBER_HOT);
        _fTimeAod = loadFont("RobotoCondensedRegular", 92, Graphics.FONT_NUMBER_HOT);
        _fValue = loadFont("RobotoCondensedBold", 34, Graphics.FONT_SMALL);
        _fDate = loadFont("RobotoCondensedRegular", 30, Graphics.FONT_TINY);
        _fSmall = loadFont("RobotoCondensedRegular", 26, Graphics.FONT_XTINY);
        _lastHandMin = -1;
    }

    private function loadFont(face as String, size as Number, fallback as FontType) as FontType {
        var f = Graphics.getVectorFont({:face => face, :size => size});
        return f != null ? f : fallback;
    }

    function onShow() as Void {
    }

    function onUpdate(dc as Dc) as Void {
        var t0 = System.getTimer();
        var clock = System.getClockTime();
        dc.setAntiAlias(true);
        dc.setColor(C_BG, C_BG);
        dc.clear();

        if (_sleeping) {
            drawAod(dc, clock);
        } else {
            drawActive(dc, clock);
        }
        logFrame(t0);
    }

    // =========================================================
    // ACTIVE PATH
    // =========================================================

    function drawActive(dc as Dc, clock as ClockTime) as Void {
        drawDial(dc);
        for (var i = 0; i < 6; i++) {
            drawSlot(dc, i, SLOT_FIELDS[i] as Number);
        }
        drawDateAndInfo(dc, 0, 0, C_SECOND, _fDate);
        if (SHOW_DIGITAL) {
            drawDigitalTime(dc, clock, 0, 0, C_TEXT, _fTime);
        }
        if (SHOW_ANALOG || !SHOW_DIGITAL) {
            updateHands(clock, false, 0, 0);
            drawHandsFilled(dc);
            if (SHOW_SECONDS) {
                drawSecondsHand(dc, clock.sec);
            }
            drawHub(dc);
        }
    }

    // Black background (no fill beyond clear), subtle ring, minute ticks and
    // hour markers from precomputed geometry. AOD: not drawn (F-A4, F-A6).
    function drawDial(dc as Dc) as Void {
        var g = _geo;
        dc.setPenWidth(2);
        dc.setColor(C_RING, Graphics.COLOR_TRANSPARENT);
        dc.drawCircle(g.cx, g.cy, g.ringR);

        dc.setPenWidth(2);
        dc.setColor(C_DIM, Graphics.COLOR_TRANSPARENT);
        var t = g.minuteTicks;
        for (var i = 0; i < 60; i++) {
            if (i % 5 != 0) {
                dc.drawLine(t[i * 4], t[i * 4 + 1], t[i * 4 + 2], t[i * 4 + 3]);
            }
        }
        for (var h = 0; h < 12; h++) {
            dc.setColor(h == 0 ? C_ACCENT : C_TEXT, Graphics.COLOR_TRANSPARENT);
            dc.fillPolygon(g.hourMarks[h]);
        }
    }

    // One data slot: icon above its value. The top slot is a single row
    // (icon left of value) to leave room for the digital time.
    // AOD: slots are not drawn; drawAod shows battery only (F-A5).
    function drawSlot(dc as Dc, index as Number, field as Number) as Void {
        var p = _geo.slots[index];
        var x = p[0] as Number;
        var y = p[1] as Number;
        var value = Metrics.text(field);
        var valueColor = C_TEXT;
        if (field == Metrics.F_BATTERY) {
            var b = Metrics.batteryLevel();
            if (b >= 0 && b <= 15) {
                valueColor = C_WARN;
            }
        }

        if (index == 0) {
            var tw = dc.getTextWidthInPixels(value, _fValue);
            var iconW = 22;
            var gap = 8;
            var left = x - (iconW + gap + tw) / 2;
            drawFieldIcon(dc, field, left + iconW / 2, y);
            dc.setColor(valueColor, Graphics.COLOR_TRANSPARENT);
            dc.drawText(left + iconW + gap, y, _fValue, value,
                Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        } else {
            drawFieldIcon(dc, field, x, y - 20);
            dc.setColor(valueColor, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x, y + 12, _fValue, value,
                Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }

    function drawFieldIcon(dc as Dc, field as Number, x as Number, y as Number) as Void {
        switch (field) {
            case Metrics.F_STEPS:
                drawStepsIcon(dc, x, y);
                break;
            case Metrics.F_FLOORS:
                drawStairsIcon(dc, x, y);
                break;
            case Metrics.F_ACTIVE_MIN:
                drawStopwatchIcon(dc, x, y, 18);
                break;
            case Metrics.F_BATTERY:
                drawBatteryIcon(dc, x, y, Metrics.batteryLevel());
                break;
            case Metrics.F_TEMPERATURE:
                drawThermometerIcon(dc, x, y);
                break;
            case Metrics.F_NOTIFICATIONS:
                drawEnvelopeIcon(dc, x, y, 24, 16, Metrics.notificationCount());
                break;
        }
    }

    // =========================================================
    // ICONOS DIBUJADOS A MANO (sin bitmaps, todo con primitivas)
    // All icons: ~22 px, 2 px strokes, secondary color, primitives only (no
    // point arrays, so nothing is allocated). Not drawn in AOD.
    // =========================================================

    // Sobre de notificación; an accent dot replaces the old count badge
    // because the count is now the slot value.
    function drawEnvelopeIcon(dc as Dc, x as Number, y as Number, w as Number, h as Number, count as Number) as Void {
        dc.setColor(C_SECOND, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        dc.drawRoundedRectangle(x - w / 2, y - h / 2, w, h, 3);
        dc.drawLine(x - w / 2 + 2, y - h / 2 + 2, x, y + 1);
        dc.drawLine(x + w / 2 - 2, y - h / 2 + 2, x, y + 1);
        if (count > 0) {
            dc.setColor(C_BG, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(x + w / 2, y - h / 2, 6);
            dc.setColor(C_ACCENT, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(x + w / 2, y - h / 2, 4);
        }
    }

    // Two footprints, offset like a stride.
    function drawStepsIcon(dc as Dc, x as Number, y as Number) as Void {
        dc.setColor(C_SECOND, Graphics.COLOR_TRANSPARENT);
        dc.fillEllipse(x - 5, y - 2, 3, 6);
        dc.fillEllipse(x - 5, y + 8, 3, 2);
        dc.fillEllipse(x + 5, y - 8, 3, 6);
        dc.fillEllipse(x + 5, y + 2, 3, 2);
    }

    // Escalera (pisos subidos): three steps rising to the right.
    function drawStairsIcon(dc as Dc, x as Number, y as Number) as Void {
        dc.setColor(C_SECOND, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(3);
        dc.drawLine(x - 11, y + 9, x - 4, y + 9);
        dc.drawLine(x - 4, y + 9, x - 4, y + 2);
        dc.drawLine(x - 4, y + 2, x + 3, y + 2);
        dc.drawLine(x + 3, y + 2, x + 3, y - 5);
        dc.drawLine(x + 3, y - 5, x + 10, y - 5);
        dc.drawLine(x + 10, y - 5, x + 10, y - 11);
    }

    // Cronómetro (minutos activos)
    function drawStopwatchIcon(dc as Dc, cx as Number, cy as Number, s as Number) as Void {
        dc.setColor(C_SECOND, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        dc.drawCircle(cx, cy + 2, s / 2);
        dc.fillRectangle(cx - 3, cy - s / 2 - 5, 6, 3);
        dc.drawLine(cx, cy - s / 2 - 2, cx, cy - s / 2 + 1);
        dc.setColor(C_ACCENT, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(cx, cy + 2, cx + 4, cy - 3);
    }

    // Battery outline with a fill proportional to the level; red when low.
    function drawBatteryIcon(dc as Dc, x as Number, y as Number, level as Number) as Void {
        var w = 24;
        var h = 13;
        dc.setColor(C_SECOND, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        dc.drawRoundedRectangle(x - w / 2 - 2, y - h / 2, w, h, 3);
        dc.fillRectangle(x + w / 2 - 1, y - 3, 3, 6);
        if (level > 0) {
            var fw = ((w - 6) * (level > 100 ? 100 : level)) / 100;
            if (fw < 2) {
                fw = 2;
            }
            dc.setColor(level <= 15 ? C_WARN : C_SECOND, Graphics.COLOR_TRANSPARENT);
            dc.fillRectangle(x - w / 2 + 1, y - h / 2 + 3, fw, h - 6);
        }
    }

    function drawThermometerIcon(dc as Dc, x as Number, y as Number) as Void {
        dc.setColor(C_SECOND, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        dc.drawRoundedRectangle(x - 3, y - 12, 7, 17, 3);
        dc.fillCircle(x, y + 7, 5);
        dc.setColor(C_ACCENT, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(x, y + 7, 2);
    }

    // =========================================================
    // TIME, DATE, HANDS
    // =========================================================

    // Weekday, day and month, localized by the system. Used by both paths:
    // active in secondary color, AOD in the dim AOD hue with the shift.
    function drawDateAndInfo(dc as Dc, dx as Number, dy as Number, color as Number, font as FontType) as Void {
        var info = Gregorian.info(Time.now(), Time.FORMAT_MEDIUM);
        var line = Lang.format("$1$ $2$ $3$", [info.day_of_week, info.day, info.month]).toUpper();
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_geo.cx + dx, _geo.dateY + dy, font, line,
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // Digital time honoring is24Hour (12 h: no leading zero). Both paths.
    function drawDigitalTime(dc as Dc, clock as ClockTime, dx as Number, dy as Number, color as Number, font as FontType) as Void {
        var hour = clock.hour;
        var text;
        if (System.getDeviceSettings().is24Hour) {
            text = hour.format("%02d") + ":" + clock.min.format("%02d");
        } else {
            hour = hour % 12;
            if (hour == 0) {
                hour = 12;
            }
            text = hour.format("%d") + ":" + clock.min.format("%02d");
        }
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_geo.cx + dx, _geo.timeY + dy, font, text,
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // Rotate hand outlines only when the minute (or mode/shift) changes;
    // the hour hand includes the minutes (0.5 deg resolution).
    function updateHands(clock as ClockTime, aod as Boolean, dx as Number, dy as Number) as Void {
        if (clock.min == _lastHandMin && aod == _lastHandAod) {
            return;
        }
        _lastHandMin = clock.min;
        _lastHandAod = aod;
        var g = _geo;
        var px = g.cx + dx;
        var py = g.cy + dy;
        var ha = ((clock.hour % 12) * 60 + clock.min) * Math.PI / 360.0;
        var ma = clock.min * Math.PI / 30.0;
        var hs = Math.sin(ha).toFloat();
        var hc = Math.cos(ha).toFloat();
        var ms = Math.sin(ma).toFloat();
        var mc = Math.cos(ma).toFloat();
        g.rotate(g.HOUR_SHAPE, g.hourPts, hs, hc, px, py);
        g.rotate(g.MIN_SHAPE, g.minPts, ms, mc, px, py);
        if (!aod) {
            g.rotate(g.HOUR_HALO, g.hourHalo, hs, hc, px, py);
            g.rotate(g.MIN_HALO, g.minHalo, ms, mc, px, py);
            g.rotate(g.MIN_TIP, g.minTip, ms, mc, px, py);
        }
    }

    // Active: solid hands with a black halo so they stay readable over the
    // digits; minute hand has an ember tip. AOD uses drawHandsOutline.
    function drawHandsFilled(dc as Dc) as Void {
        var g = _geo;
        dc.setColor(C_BG, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon(g.hourHalo);
        dc.setColor(C_HAND, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon(g.hourPts);
        dc.setColor(C_BG, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon(g.minHalo);
        dc.setColor(C_HAND, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon(g.minPts);
        dc.setColor(C_ACCENT, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon(g.minTip);
    }

    // AOD: 2 px outlines; each hand is first filled with black (unlit) so
    // the minute hand occludes the hour hand and the digits cleanly. A small
    // hollow pivot moves with the burn-in shift (no fixed hub, F-A4).
    function drawHandsOutline(dc as Dc, color as Number, px as Number, py as Number) as Void {
        var g = _geo;
        dc.setPenWidth(2);
        dc.setColor(C_BG, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon(g.hourPts);
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        outline(dc, g.hourPts);
        dc.setColor(C_BG, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon(g.minPts);
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        outline(dc, g.minPts);
        dc.setColor(C_BG, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(px, py, 6);
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.drawCircle(px, py, 5);
    }

    private function outline(dc as Dc, pts as Array<Point2D>) as Void {
        var n = pts.size();
        for (var i = 0; i < n; i++) {
            var a = pts[i];
            var b = pts[(i + 1) % n];
            dc.drawLine(a[0], a[1], b[0], b[1]);
        }
    }

    // Optional seconds hand (D4): active path only, never in AOD. Thin
    // accent line with a short counterweight; one sin/cos per second.
    function drawSecondsHand(dc as Dc, sec as Number) as Void {
        var a = sec * Math.PI / 30.0;
        var s = Math.sin(a);
        var c = Math.cos(a);
        var g = _geo;
        dc.setColor(C_ACCENT, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        dc.drawLine((g.cx - 30 * s).toNumber(), (g.cy + 30 * c).toNumber(),
                    (g.cx + 190 * s).toNumber(), (g.cy - 190 * c).toNumber());
    }

    // Fixed hub: active path only (F-A4: no static hub in AOD).
    function drawHub(dc as Dc) as Void {
        dc.setColor(C_ACCENT, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(_geo.cx, _geo.cy, 9);
        dc.setColor(C_BG, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(_geo.cx, _geo.cy, 4);
    }

    // =========================================================
    // AOD PATH (once per minute, F-A1..F-A7)
    // =========================================================

    // Black background (clear only), thin time font, date, outline hands,
    // a small 12 o'clock dot and battery %. No dial, ticks, hub, icons or
    // slots. Everything moves together by the burn-in shift when required.
    function drawAod(dc as Dc, clock as ClockTime) as Void {
        var dx = 0;
        var dy = 0;
        var settings = System.getDeviceSettings();
        if ((settings has :requiresBurnInProtection) && settings.requiresBurnInProtection) {
            dx = _geo.shiftX(clock.min);
            dy = _geo.shiftY(clock.min);
        }
        var g = _geo;

        dc.setColor(C_AOD_DIM, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(g.cx + dx, g.cy - g.ringR + 8 + dy, 3);

        drawDateAndInfo(dc, dx, dy, C_AOD, _fDate);
        if (SHOW_DIGITAL) {
            drawDigitalTime(dc, clock, dx, dy, C_AOD, _fTimeAod);
        }
        dc.setColor(C_AOD, Graphics.COLOR_TRANSPARENT);
        var slot = g.slots[5];
        dc.drawText((slot[0] as Number) + dx, (slot[1] as Number) + dy, _fSmall,
            Metrics.battery(), Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

        if (SHOW_ANALOG || !SHOW_DIGITAL) {
            updateHands(clock, true, dx, dy);
            drawHandsOutline(dc, C_AOD, g.cx + dx, g.cy + dy);
        }
    }

    // Debug builds only: log frame time and heap use once a minute and on
    // mode change. Stripped from release builds.
    (:debug)
    private var _frames as Number = 0;

    (:debug)
    function logFrame(t0 as Number) as Void {
        var ms = System.getTimer() - t0;
        if (_frames % 60 == 0 || _sleeping) {
            var st = System.getSystemStats();
            System.println(Lang.format("frame mode=$1$ ms=$2$ used=$3$ free=$4$ total=$5$",
                [_sleeping ? "AOD" : "ACTIVE", ms, st.usedMemory, st.freeMemory, st.totalMemory]));
        }
        _frames++;
    }

    (:release)
    function logFrame(t0 as Number) as Void {
    }

    function onHide() as Void {
    }

    // Leaving low power: back to the active path.
    function onExitSleep() as Void {
        _sleeping = false;
        _lastHandMin = -1;
        WatchUi.requestUpdate();
    }

    // Entering low power: switch to the AOD path.
    function onEnterSleep() as Void {
        _sleeping = true;
        _lastHandMin = -1;
        WatchUi.requestUpdate();
    }

}
