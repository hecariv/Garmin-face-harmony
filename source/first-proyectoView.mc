import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.Math;
import Toybox.Weather;

// Hybrid watch face reproducing the authorized reference design
// (ARCHITECTURE.md D11). Two paths:
//   ACTIVE  preset dial (drawActive): shaded face, bar indices, crosshair,
//           weather + date, three left rows, hours over minutes, open-frame
//           hands, seconds hand. Colors come from the preset (Theme.mc).
//   AOD     dedicated low-power frame (drawAod): always black, thin
//           outlines, time + date + battery only, burn-in shift.
//           See ARCHITECTURE §2.3.
class first_proyectoView extends WatchUi.WatchFace {

    // --- Constants until M4 turns them into settings (D1, D4, F-C2) ---
    const SHOW_ANALOG = true;
    const SHOW_DIGITAL = true;
    const PRESET_ID = Theme.GREEN;

    // AOD colors are fixed and independent of the preset: black
    // background, one dim gray (6.2:1 on black).
    const C_BG = 0x000000;
    const C_AOD = 0x8C8C8C;
    const C_AOD_DIM = 0x505050;

    // Slot assignment of the first reference variant. Order matches
    // Geometry.slots: weather, top right, left rows top/middle/bottom,
    // battery. Weather (0) and battery (5) have fixed renderers.
    const SLOT_FIELDS = [
        Metrics.F_TEMPERATURE, Metrics.F_NOTIFICATIONS, Metrics.F_BODY_BATTERY,
        Metrics.F_STEPS, Metrics.F_HEART_RATE, Metrics.F_BATTERY
    ];

    private var _geo as Geometry;
    private var _sleeping as Boolean = false;
    // Hand cache key: hour * 60 + minute (-1 = invalid), plus the mode.
    private var _lastHandKey as Number = -1;
    private var _lastHandAod as Boolean = false;

    // Active palette, copied from the preset in onLayout (never read per
    // frame from the table). _shade: one color per inner-shadow step.
    private var _dial as Number = 0;
    private var _rim as Number = 0;
    private var _ink as Number = 0;
    private var _iconBig as Number = 0;
    private var _icon as Number = 0;
    private var _rule as Number = 0;
    private var _hand as Number = 0;
    private var _seconds as Number = 0;
    private var _warn as Number = 0;
    private var _handShadow as Number = 0;
    private var _showSeconds as Boolean = true;
    private var _shade as Array<Number> = [] as Array<Number>;
    // Static dial layer (shadow ramp, rim, crosshair, bars), rendered once
    // into the graphics pool and blitted each frame. The system may evict
    // it: layer() rebuilds on demand. Never drawn in AOD.
    private var _layer as Graphics.BufferedBitmapReference or Null = null;
    private var _w as Number = 454;
    private var _h as Number = 454;
    private var _barA as Array<Number> = [] as Array<Number>;   // bar shadow tones
    private var _barB as Array<Number> = [] as Array<Number>;

    // Fonts are loaded once in onLayout; vector fonts live in the graphics
    // pool. Each falls back to a system font if the face is missing.
    // _a*: ascents, so text can be placed on measured baselines.
    private var _fBig as FontType = Graphics.FONT_NUMBER_HOT;
    private var _fVal as FontType = Graphics.FONT_SMALL;
    private var _fPct as FontType = Graphics.FONT_XTINY;
    private var _fBadge as FontType = Graphics.FONT_XTINY;
    private var _fTimeAod as FontType = Graphics.FONT_NUMBER_HOT;
    private var _fDate as FontType = Graphics.FONT_TINY;
    private var _fSmall as FontType = Graphics.FONT_XTINY;
    private var _aBig as Number = 0;
    private var _aVal as Number = 0;
    private var _aPct as Number = 0;

    function initialize() {
        WatchFace.initialize();
        _geo = new Geometry();
    }

    function onLayout(dc as Dc) as Void {
        _w = dc.getWidth();
        _h = dc.getHeight();
        _geo.build(_w, _h);
        applyPreset(PRESET_ID);
        _fBig = loadFont("RobotoRegular", 120, Graphics.FONT_NUMBER_HOT);
        _fVal = loadFont("RobotoRegular", 35, Graphics.FONT_SMALL);
        _fPct = loadFont("RobotoRegular", 23, Graphics.FONT_XTINY);
        _fBadge = loadFont("RobotoRegular", 22, Graphics.FONT_XTINY);
        _fTimeAod = loadFont("RobotoCondensedRegular", 92, Graphics.FONT_NUMBER_HOT);
        _fDate = loadFont("RobotoCondensedRegular", 27, Graphics.FONT_TINY);
        _fSmall = loadFont("RobotoCondensedRegular", 26, Graphics.FONT_XTINY);
        _aBig = Graphics.getFontAscent(_fBig);
        _aVal = Graphics.getFontAscent(_fVal);
        _aPct = Graphics.getFontAscent(_fPct);
        _lastHandKey = -1;
        _layer = null;
    }

    // Copy a preset into fields and precompute the shadow ramp. M4 calls
    // this again on settings change.
    function applyPreset(id as Number) as Void {
        var p = Theme.palette(id);
        _dial = p[Theme.DIAL];
        _rim = p[Theme.RIM];
        _ink = p[Theme.INK];
        _iconBig = p[Theme.ICON_BIG];
        _icon = p[Theme.ICON];
        _rule = p[Theme.RULE];
        _hand = p[Theme.HAND];
        _seconds = p[Theme.SECONDS];
        _warn = p[Theme.WARN];
        _showSeconds = Theme.flag(id, Theme.F_SECONDS);
        _handShadow = mix(_dial, 0x000000, 0.3);
        _layer = null;
        var n = _geo.SHADE_STEPS;
        _shade = new Array<Number>[n];
        for (var k = 0; k < n; k++) {
            // Darkness falls off with (1 - t)^1.7 (fit on the reference).
            var t = k.toFloat() / (n - 1);
            _shade[k] = mix(_dial, p[Theme.SHADOW], Math.pow(1.0 - t, 1.7).toFloat());
        }
        // Bar shadow tones: the local face tone darkened (faint wide layer,
        // darker tight layer), so the shadow follows the dial's gradient.
        _barA = new Array<Number>[12];
        _barB = new Array<Number>[12];
        for (var i = 0; i < 12; i++) {
            var m = _geo.barMid[i];
            var local = shadeAt(m[0] as Number, m[1] as Number);
            _barA[i] = mix(local, 0x000000, 0.22);
            _barB[i] = mix(local, 0x000000, 0.42);
        }
    }

    // The visible face tone at (x, y): the last (lightest) shadow circle that
    // covers the point, as drawDial paints them.
    private function shadeAt(x as Number, y as Number) as Number {
        var g = _geo;
        for (var k = g.SHADE_STEPS - 1; k >= 0; k--) {
            var dx = x - g.cx;
            var dy = y - g.shadeY[k];
            if (dx * dx + dy * dy <= g.shadeR[k] * g.shadeR[k]) {
                return _shade[k];
            }
        }
        return _dial;
    }

    // Per-channel blend: f = 0 gives a, f = 1 gives b.
    private function mix(a as Number, b as Number, f as Float) as Number {
        var r = ((a >> 16) & 0xFF) + ((((b >> 16) & 0xFF) - ((a >> 16) & 0xFF)) * f);
        var g = ((a >> 8) & 0xFF) + ((((b >> 8) & 0xFF) - ((a >> 8) & 0xFF)) * f);
        var bl = (a & 0xFF) + (((b & 0xFF) - (a & 0xFF)) * f);
        return (r.toNumber() << 16) | (g.toNumber() << 8) | bl.toNumber();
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
        var bmp = layer();
        if (bmp != null) {
            dc.drawBitmap(0, 0, bmp);
        } else {
            drawDial(dc);
        }
        drawWeather(dc);
        drawDate(dc);
        for (var i = 2; i < 5; i++) {
            drawRow(dc, i, SLOT_FIELDS[i] as Number);
        }
        drawTopRight(dc, SLOT_FIELDS[1] as Number);
        drawBattery(dc);
        if (SHOW_DIGITAL) {
            drawHoursMinutes(dc, clock);
        }
        if (SHOW_ANALOG || !SHOW_DIGITAL) {
            updateHands(clock, false, 0, 0);
            drawHands(dc);
            if (_showSeconds) {
                drawSecondsHand(dc, clock.sec);
            }
            dc.setColor(_seconds, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(_geo.cx, _geo.cy, _geo.HUB_R);
        }
    }

    // The static dial layer, rebuilt if it was never built or was evicted
    // from the graphics pool. Null if the pool cannot hold it (the caller
    // then draws the dial directly, slowly).
    private function layer() as BufferedBitmap or Null {
        if (_layer != null) {
            var b = (_layer as Graphics.BufferedBitmapReference).get();
            if (b != null) {
                return b as BufferedBitmap;
            }
        }
        try {
            var ref = Graphics.createBufferedBitmap({:width => _w, :height => _h});
            var bmp = ref.get();
            if (bmp == null) {
                return null;
            }
            var bdc = (bmp as BufferedBitmap).getDc();
            bdc.setAntiAlias(true);
            bdc.setColor(C_BG, C_BG);
            bdc.clear();
            drawDial(bdc);
            _layer = ref;
            return bmp as BufferedBitmap;
        } catch (e) {
            return null;
        }
    }

    // Recessed face: rim disc, shadow ramp inside the face (offset circles,
    // darkest first, each kept inside the face), crosshair, twelve bar indices with a rim-colored cut where face and
    // rim meet. AOD: not drawn (F-A4, F-A6).
    function drawDial(dc as Dc) as Void {
        var g = _geo;
        dc.setColor(_rim, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(g.cx, g.cy, g.radius);
        for (var k = 0; k < g.SHADE_STEPS; k++) {
            dc.setColor(_shade[k], Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(g.cx, g.shadeY[k], g.shadeR[k]);
        }

        dc.setColor(_rule, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        dc.drawLine(g.cx - g.ruleR, g.cy, g.cx + g.ruleR, g.cy);
        dc.drawLine(g.cx, g.cy - g.ruleR, g.cx, g.cy + g.ruleR);

        for (var i = 0; i < 12; i++) {
            dc.setColor(_barA[i], Graphics.COLOR_TRANSPARENT);
            dc.fillPolygon(g.barShadowA[i]);
            dc.setColor(_barB[i], Graphics.COLOR_TRANSPARENT);
            dc.fillPolygon(g.barShadowB[i]);
        }
        dc.setColor(_ink, Graphics.COLOR_TRANSPARENT);
        for (var i = 0; i < 12; i++) {
            dc.fillPolygon(g.bars[i]);
        }
        dc.setColor(_rim, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(g.gapPen);
        dc.drawCircle(g.cx, g.cy, g.gapR);
    }

    // Text with its baseline at `base` (vector fonts draw from the top of
    // the ascent box).
    private function drawBase(dc as Dc, x as Number, base as Number, font as FontType,
                              ascent as Number, text as String, just as Number) as Void {
        dc.drawText(x, base - ascent, font, text, just);
    }

    // Weather: large condition icon, temperature to its lower left.
    function drawWeather(dc as Dc) as Void {
        var p = _geo.slots[0];
        drawWeatherIcon(dc, p[0] as Number, p[1] as Number, Metrics.weatherCondition());
        dc.setColor(_ink, Graphics.COLOR_TRANSPARENT);
        drawBase(dc, _geo.tempX, _geo.tempBase, _fVal, _aVal,
            Metrics.text(SLOT_FIELDS[0] as Number), Graphics.TEXT_JUSTIFY_LEFT);
    }

    // "Mon - 5  Oct" (system-localized names), centred left of the rule.
    function drawDate(dc as Dc) as Void {
        var info = Gregorian.info(Time.now(), Time.FORMAT_MEDIUM);
        var line = Lang.format("$1$ - $2$  $3$", [info.day_of_week, info.day, info.month]);
        dc.setColor(_ink, Graphics.COLOR_TRANSPARENT);
        drawBase(dc, _geo.dateX, _geo.dateBase, _fVal, _aVal, line, Graphics.TEXT_JUSTIFY_CENTER);
    }

    // Left rows: icon, value to its right.
    function drawRow(dc as Dc, index as Number, field as Number) as Void {
        var p = _geo.slots[index];
        var y = p[1] as Number;
        drawFieldIcon(dc, field, p[0] as Number, y);
        dc.setColor(_ink, Graphics.COLOR_TRANSPARENT);
        drawBase(dc, _geo.valueX, y + _geo.rowBase, _fVal, _aVal, Metrics.text(field),
            Graphics.TEXT_JUSTIFY_LEFT);
    }

    // Top right: notifications as an envelope with a count badge.
    function drawTopRight(dc as Dc, field as Number) as Void {
        var p = _geo.slots[1];
        drawEnvelope(dc, p[0] as Number, p[1] as Number, Metrics.notificationCount());
    }

    // Battery: bolt, value, smaller "%"; warn color when low.
    function drawBattery(dc as Dc) as Void {
        var p = _geo.slots[5];
        var x = p[0] as Number;
        var y = p[1] as Number;
        var b = Metrics.batteryLevel();
        var color = (b >= 0 && b <= 15) ? _warn : _ink;
        dc.setColor(_icon, Graphics.COLOR_TRANSPARENT);
        drawBolt(dc, x, y);
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        var base = y + _geo.rowBase;
        var v = b < 0 ? Metrics.NO_DATA : b.format("%d");
        drawBase(dc, _geo.battX, base, _fVal, _aVal, v, Graphics.TEXT_JUSTIFY_LEFT);
        var w = dc.getTextWidthInPixels(v, _fVal);
        drawBase(dc, _geo.battX + w + 2, base, _fPct, _aPct, "%", Graphics.TEXT_JUSTIFY_LEFT);
    }

    // Hours over minutes, right of the vertical rule, honoring is24Hour.
    function drawHoursMinutes(dc as Dc, clock as ClockTime) as Void {
        var hour = clock.hour;
        if (!System.getDeviceSettings().is24Hour) {
            hour = hour % 12;
            if (hour == 0) {
                hour = 12;
            }
        }
        dc.setColor(_ink, Graphics.COLOR_TRANSPARENT);
        drawBase(dc, _geo.hourX, _geo.hourBase, _fBig, _aBig, hour.format("%02d"),
            Graphics.TEXT_JUSTIFY_LEFT);
        drawBase(dc, _geo.hourX, _geo.minBase, _fBig, _aBig, clock.min.format("%02d"),
            Graphics.TEXT_JUSTIFY_LEFT);
    }

    // =========================================================
    // ICONS (primitives only, no bitmaps; nothing allocated except the
    // small literal point lists of the filled glyphs). Not drawn in AOD.
    // =========================================================

    function drawFieldIcon(dc as Dc, field as Number, x as Number, y as Number) as Void {
        dc.setColor(_icon, Graphics.COLOR_TRANSPARENT);
        switch (field) {
            case Metrics.F_BODY_BATTERY:
                drawHeadIcon(dc, x, y);
                break;
            case Metrics.F_STEPS:
                drawFeetIcon(dc, x, y);
                break;
            case Metrics.F_HEART_RATE:
                drawHeartIcon(dc, x, y);
                break;
        }
    }

    // Head in profile (facing right) with a bolt cut out: body battery.
    function drawHeadIcon(dc as Dc, x as Number, y as Number) as Void {
        dc.fillCircle(x - 1, y - 3, 9);
        dc.fillPolygon([[x + 6, y - 6], [x + 11, y + 1], [x + 7, y + 2], [x + 7, y + 6],
            [x + 3, y + 7], [x + 3, y + 11], [x - 8, y + 11], [x - 8, y + 2]]);
        dc.setColor(_dial, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([[x + 1, y - 10], [x - 5, y - 2], [x - 1, y - 2], [x - 3, y + 5],
            [x + 3, y - 4], [x - 1, y - 4]]);
    }

    // Two shoe soles in a stride: steps.
    function drawFeetIcon(dc as Dc, x as Number, y as Number) as Void {
        dc.fillEllipse(x + 4, y - 6, 5, 7);
        dc.fillEllipse(x + 4, y + 5, 4, 3);
        dc.fillEllipse(x - 5, y + 2, 5, 7);
        dc.fillEllipse(x - 5, y + 13, 4, 3);
    }

    // Filled heart: heart rate.
    function drawHeartIcon(dc as Dc, x as Number, y as Number) as Void {
        dc.fillCircle(x - 5, y - 4, 6);
        dc.fillCircle(x + 5, y - 4, 6);
        dc.fillPolygon([[x - 11, y - 2], [x + 11, y - 2], [x, y + 11]]);
    }

    // Lightning bolt beside the battery value: an upper wedge with a vertical
    // right edge over a tapering tail (about 11 x 22 px).
    function drawBolt(dc as Dc, x as Number, y as Number) as Void {
        dc.fillPolygon([[x + 4, y - 11], [x + 5, y], [x - 6, y + 11], [x - 2, y + 1],
            [x - 6, y]]);
    }

    // Envelope outline with the flap, and a ringed count badge over its
    // top-right corner when there are notifications.
    function drawEnvelope(dc as Dc, x as Number, y as Number, count as Number) as Void {
        dc.setColor(_icon, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(3);
        dc.drawRectangle(x - 18, y - 13, 37, 26);
        dc.drawLine(x - 17, y - 12, x, y + 3);
        dc.drawLine(x, y + 3, x + 17, y - 12);
        dc.drawLine(x - 17, y + 12, x - 5, y - 2);
        dc.drawLine(x + 17, y + 12, x + 5, y - 2);
        if (count > 0) {
            var bx = x + 18;
            var by = y - 14;
            dc.setColor(_dial, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(bx, by, 17);
            dc.setColor(_icon, Graphics.COLOR_TRANSPARENT);
            dc.setPenWidth(3);
            dc.drawCircle(bx, by, 15);
            dc.drawText(bx, by, _fBadge, count > 9 ? "9+" : count.format("%d"),
                Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }

    // Large weather icon centred on the sun (x, y). Conditions map to six
    // glyphs: sun, sun + cloud, cloud, rain, snow, storm; fog draws three
    // bars. Unknown draws sun + cloud outline only when data exists.
    function drawWeatherIcon(dc as Dc, x as Number, y as Number, cond as Number) as Void {
        if (cond < 0) {
            return;
        }
        var kind = weatherKind(cond);
        dc.setColor(_iconBig, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(5);
        if (kind == 0 || kind == 1) {
            // Sun: arc open at the bottom right where the cloud sits, plus
            // five rays (full disc and eight rays when clear).
            if (kind == 0) {
                dc.drawCircle(x, y, 24);
            } else {
                dc.drawArc(x, y, 24, Graphics.ARC_COUNTER_CLOCKWISE, 341, 222);
            }
            dc.drawLine(x, y - 36, x, y - 48);
            dc.drawLine(x - 36, y, x - 48, y);
            dc.drawLine(x + 36, y, x + 48, y);
            dc.drawLine(x - 26, y - 26, x - 34, y - 34);
            dc.drawLine(x + 26, y - 26, x + 34, y - 34);
            if (kind == 0) {
                dc.drawLine(x, y + 36, x, y + 48);
                dc.drawLine(x - 26, y + 26, x - 34, y + 34);
                dc.drawLine(x + 26, y + 26, x + 34, y + 34);
            } else {
                drawCloud(dc, x - 24, y + 13);
            }
            return;
        }
        if (kind == 6) {
            dc.drawLine(x - 30, y - 10, x + 30, y - 10);
            dc.drawLine(x - 38, y + 4, x + 38, y + 4);
            dc.drawLine(x - 30, y + 18, x + 30, y + 18);
            return;
        }
        // Cloud-based glyphs, cloud raised so precipitation fits below.
        drawCloud(dc, x - 37, y - 18);
        dc.setColor(_iconBig, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(4);
        if (kind == 3) {
            dc.drawLine(x - 12, y + 30, x - 17, y + 42);
            dc.drawLine(x + 2, y + 30, x - 3, y + 42);
            dc.drawLine(x + 16, y + 30, x + 11, y + 42);
        } else if (kind == 4) {
            dc.fillCircle(x - 14, y + 34, 3);
            dc.fillCircle(x + 1, y + 40, 3);
            dc.fillCircle(x + 16, y + 34, 3);
        } else if (kind == 5) {
            dc.fillPolygon([[x + 4, y + 22], [x - 8, y + 38], [x, y + 38], [x - 5, y + 50],
                [x + 10, y + 32], [x + 2, y + 32]]);
        }
    }

    // Cloud outline: a silhouette in the icon color with the dial color
    // filled 5 px inside, so the stroke follows every lobe. (ox, oy) is the
    // top-left of its 75 x 36 box: a base bar, a small left lobe, a large
    // main lobe and a wide right block.
    function drawCloud(dc as Dc, ox as Number, oy as Number) as Void {
        var o = 0;
        for (var pass = 0; pass < 2; pass++) {
            dc.setColor(pass == 0 ? _iconBig : _dial, Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(ox + o, oy + 15 + o, 75 - 2 * o, 21 - 2 * o, 10 - o);
            dc.fillCircle(ox + 14, oy + 22, 14 - o);
            dc.fillCircle(ox + 36, oy + 16, 16 - o);
            dc.fillRoundedRectangle(ox + 44 + o, oy + 7 + o, 31 - 2 * o, 29 - 2 * o, 14 - o);
            o = 5;
        }
    }

    // Weather.CONDITION_* to glyph: 0 sun, 1 sun + cloud, 2 cloud, 3 rain,
    // 4 snow, 5 storm, 6 fog.
    function weatherKind(c as Number) as Number {
        switch (c) {
            case Weather.CONDITION_CLEAR:
            case Weather.CONDITION_MOSTLY_CLEAR:
            case Weather.CONDITION_FAIR:
                return 0;
            case Weather.CONDITION_PARTLY_CLOUDY:
            case Weather.CONDITION_PARTLY_CLEAR:
            case Weather.CONDITION_THIN_CLOUDS:
                return 1;
            case Weather.CONDITION_RAIN:
            case Weather.CONDITION_LIGHT_RAIN:
            case Weather.CONDITION_HEAVY_RAIN:
            case Weather.CONDITION_SCATTERED_SHOWERS:
            case Weather.CONDITION_SHOWERS:
            case Weather.CONDITION_LIGHT_SHOWERS:
            case Weather.CONDITION_HEAVY_SHOWERS:
            case Weather.CONDITION_CHANCE_OF_SHOWERS:
            case Weather.CONDITION_CLOUDY_CHANCE_OF_RAIN:
            case Weather.CONDITION_DRIZZLE:
            case Weather.CONDITION_FREEZING_RAIN:
            case Weather.CONDITION_UNKNOWN_PRECIPITATION:
                return 3;
            case Weather.CONDITION_SNOW:
            case Weather.CONDITION_LIGHT_SNOW:
            case Weather.CONDITION_HEAVY_SNOW:
            case Weather.CONDITION_WINTRY_MIX:
            case Weather.CONDITION_RAIN_SNOW:
            case Weather.CONDITION_LIGHT_RAIN_SNOW:
            case Weather.CONDITION_HEAVY_RAIN_SNOW:
            case Weather.CONDITION_CHANCE_OF_SNOW:
            case Weather.CONDITION_CHANCE_OF_RAIN_SNOW:
            case Weather.CONDITION_CLOUDY_CHANCE_OF_SNOW:
            case Weather.CONDITION_CLOUDY_CHANCE_OF_RAIN_SNOW:
            case Weather.CONDITION_FLURRIES:
            case Weather.CONDITION_SLEET:
            case Weather.CONDITION_ICE_SNOW:
            case Weather.CONDITION_HAIL:
            case Weather.CONDITION_ICE:
                return 4;
            case Weather.CONDITION_THUNDERSTORMS:
            case Weather.CONDITION_SCATTERED_THUNDERSTORMS:
            case Weather.CONDITION_CHANCE_OF_THUNDERSTORMS:
            case Weather.CONDITION_TORNADO:
            case Weather.CONDITION_HURRICANE:
            case Weather.CONDITION_TROPICAL_STORM:
            case Weather.CONDITION_SQUALL:
                return 5;
            case Weather.CONDITION_FOG:
            case Weather.CONDITION_MIST:
            case Weather.CONDITION_HAZY:
            case Weather.CONDITION_HAZE:
            case Weather.CONDITION_DUST:
            case Weather.CONDITION_SMOKE:
            case Weather.CONDITION_SAND:
            case Weather.CONDITION_SANDSTORM:
            case Weather.CONDITION_VOLCANIC_ASH:
                return 6;
        }
        return 2;
    }

    // =========================================================
    // HANDS
    // =========================================================

    // Active: soft drop shadow (the hand quads shifted down-right in a
    // darkened dial tone, so the open slot stays clear), then the open-frame hands (four filled quads
    // each; the slot between the rails stays open), hour first. AOD uses
    // drawHandsOutline.
    function drawHands(dc as Dc) as Void {
        var g = _geo;
        dc.setColor(_handShadow, Graphics.COLOR_TRANSPARENT);
        for (var i = 0; i < 4; i++) {
            dc.fillPolygon(g.hourShadow[i]);
            dc.fillPolygon(g.minShadow[i]);
        }
        dc.setColor(_hand, Graphics.COLOR_TRANSPARENT);
        for (var i = 0; i < 4; i++) {
            dc.fillPolygon(g.hourParts[i]);
        }
        for (var i = 0; i < 4; i++) {
            dc.fillPolygon(g.minParts[i]);
        }
    }

    // Seconds hand (active only, never in AOD): thin line with a wider
    // counterweight tail; one sin/cos per second.
    function drawSecondsHand(dc as Dc, sec as Number) as Void {
        var a = sec * Math.PI / 30.0;
        var s = Math.sin(a);
        var c = Math.cos(a);
        var g = _geo;
        var ex = (g.cx + g.SEC_LEN * s).toNumber();
        var ey = (g.cy - g.SEC_LEN * c).toNumber();
        dc.setColor(_handShadow, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(3);
        dc.drawLine(g.cx + g.SHADOW_DX, g.cy + g.SHADOW_DY, ex + g.SHADOW_DX, ey + g.SHADOW_DY);
        dc.setColor(_seconds, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(g.cx, g.cy, ex, ey);
        dc.setPenWidth(g.SEC_TAIL_HALF * 2);
        dc.drawLine((g.cx - g.SEC_TAIL_START * s).toNumber(), (g.cy + g.SEC_TAIL_START * c).toNumber(),
                    (g.cx - g.SEC_TAIL * s).toNumber(), (g.cy + g.SEC_TAIL * c).toNumber());
    }

    // AOD date: weekday, day and month (system-localized) in one dim color,
    // moved by the burn-in shift. The active path uses drawSkyLine.
    function drawDateAndInfo(dc as Dc, dx as Number, dy as Number) as Void {
        var info = Gregorian.info(Time.now(), Time.FORMAT_MEDIUM);
        var line = Lang.format("$1$ $2$ $3$", [info.day_of_week, info.day, info.month]).toUpper();
        dc.setColor(C_AOD, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_geo.cx + dx, _geo.dateY + dy, _fDate, line,
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // Digital time honoring is24Hour (12 h: no leading zero), one line in
    // one weight. Active: condensed bold in the strong ink. AOD: thin
    // regular weight in the dim color, moved by the burn-in shift.
    function drawDigitalTime(dc as Dc, clock as ClockTime, dx as Number, dy as Number, aod as Boolean) as Void {
        var hour = clock.hour;
        var hh;
        if (System.getDeviceSettings().is24Hour) {
            hh = hour.format("%02d");
        } else {
            hour = hour % 12;
            if (hour == 0) {
                hour = 12;
            }
            hh = hour.format("%d");
        }
        var text = hh + ":" + clock.min.format("%02d");
        dc.setColor(C_AOD, Graphics.COLOR_TRANSPARENT);
        dc.drawText(_geo.cx + dx, _geo.timeY + dy, _fTimeAod, text,
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // Rotate hand shapes only when the hour/minute or the mode changes
    // (the shift changes with the minute). The hour hand includes the
    // minutes (0.5 deg steps); the minute hand steps per minute, as on the
    // reference. The key includes the hour so a jump of exactly N hours
    // (time zone or DST change, simulator time edits) still moves the hour
    // hand.
    function updateHands(clock as ClockTime, aod as Boolean, dx as Number, dy as Number) as Void {
        var key = clock.hour * 60 + clock.min;
        if (key == _lastHandKey && aod == _lastHandAod) {
            return;
        }
        _lastHandKey = key;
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
        if (aod) {
            g.rotate(g.HOUR_BODY, g.hourPts, hs, hc, px, py);
            g.rotate(g.MIN_BODY, g.minPts, ms, mc, px, py);
            return;
        }
        for (var i = 0; i < 4; i++) {
            g.rotateAt(g.HOUR_PARTS, i * 4, g.hourShadow[i], hs, hc, px + g.SHADOW_DX, py + g.SHADOW_DY);
            g.rotateAt(g.MIN_PARTS, i * 4, g.minShadow[i], ms, mc, px + g.SHADOW_DX, py + g.SHADOW_DY);
            g.rotateAt(g.HOUR_PARTS, i * 4, g.hourParts[i], hs, hc, px, py);
            g.rotateAt(g.MIN_PARTS, i * 4, g.minParts[i], ms, mc, px, py);
        }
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

    // =========================================================
    // AOD PATH (once per minute, F-A1..F-A7)
    // =========================================================

    // Always black whatever the theme (clear only), thin time font, date,
    // outline hands, a small 12 o'clock dot and battery %. No dial, scale,
    // hub, gauges, icons or slots. Everything moves together by the
    // burn-in shift when required.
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
        dc.fillCircle(g.cx + dx, g.cy - 181 + dy, 3);

        drawDateAndInfo(dc, dx, dy);
        if (SHOW_DIGITAL) {
            drawDigitalTime(dc, clock, dx, dy, true);
        }
        dc.setColor(C_AOD, Graphics.COLOR_TRANSPARENT);
        dc.drawText(g.cx + dx, g.aodBatteryY + dy, _fSmall,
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
        _lastHandKey = -1;
        WatchUi.requestUpdate();
    }

    // Entering low power: switch to the AOD path.
    function onEnterSleep() as Void {
        _sleeping = true;
        _lastHandKey = -1;
        WatchUi.requestUpdate();
    }

}
