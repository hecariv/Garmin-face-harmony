import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;
import Toybox.Time;
import Toybox.Time.Gregorian;
import Toybox.ActivityMonitor;
import Toybox.Math;
import Toybox.Weather;

class first_proyectoView extends WatchUi.WatchFace {

    function initialize() {
        WatchFace.initialize();
    }

    function onLayout(dc as Dc) as Void {
    }

    function onShow() as Void {
    }

    function onUpdate(dc as Dc) as Void {
        var width = dc.getWidth();
        var height = dc.getHeight();
        var cx = width / 2;
        var cy = height / 2;

        drawGradientBackground(dc, cx, cy, width, height);

        var crossMargin = (width * 0.12).toNumber();
        var centerGap = 18; // hueco donde la cruz NO se toca en el centro

        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(3);
        // Vertical: arriba y abajo, con hueco alrededor de cy
        dc.drawLine(cx, crossMargin, cx, cy - centerGap);
        dc.drawLine(cx, cy + centerGap, cx, height - crossMargin);
        // Horizontal: izquierda y derecha, con hueco alrededor de cx
        dc.drawLine(crossMargin, cy, cx - centerGap, cy);
        dc.drawLine(cx + centerGap, cy, width - crossMargin, cy);

        drawTickMarks(dc, cx, cy, width);
        drawDateAndInfo(dc, cx, cy);
        drawNotifAndHour(dc, cx, cy);
        drawMetrics(dc, cx, cy, height);
        drawMinuteAndBattery(dc, cx, cy, height);
    }

    function drawGradientBackground(dc as Dc, cx as Number, cy as Number, width as Number, height as Number) as Void {
        var maxR = (Math.sqrt((cx * cx + cy * cy).toFloat())).toNumber();
        var steps = 24;

        var edgeColor = 0xA0A0A0;
        var centerColor = 0xEDEDED;

        for (var i = 0; i < steps; i++) {
            var t = i.toFloat() / (steps - 1);
            var r = maxR - (maxR * i) / steps;

            dc.setColor(interpolateColor(edgeColor, centerColor, t), Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(cx, cy, r);
        }
    }

    function interpolateColor(c1 as Number, c2 as Number, t as Float) as Number {
        var r1 = (c1 >> 16) & 0xFF;
        var g1 = (c1 >> 8) & 0xFF;
        var b1 = c1 & 0xFF;

        var r2 = (c2 >> 16) & 0xFF;
        var g2 = (c2 >> 8) & 0xFF;
        var b2 = c2 & 0xFF;

        var r = (r1 + (r2 - r1) * t).toNumber();
        var g = (g1 + (g2 - g1) * t).toNumber();
        var b = (b1 + (b2 - b1) * t).toNumber();

        return (r << 16) | (g << 8) | b;
    }

    // =========================================================
    // ICONOS DIBUJADOS A MANO (sin bitmaps, todo con primitivas)
    // =========================================================

    // Sobre de notificación con globo de conteo arriba-derecha
    function drawEnvelopeIcon(dc as Dc, x as Number, y as Number, w as Number, h as Number, count as Number) as Void {
        dc.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        dc.drawRectangle(x - w / 2, y - h / 2, w, h);
        // Solapa del sobre (dos líneas formando una V)
        dc.drawLine(x - w / 2, y - h / 2, x, y + h / 6);
        dc.drawLine(x + w / 2, y - h / 2, x, y + h / 6);
        dc.setPenWidth(1);

        // Globo de conteo
        var badgeR = h / 2;
        var badgeX = x + w / 2;
        var badgeY = y - h / 2;
        dc.setColor(Graphics.COLOR_RED, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(badgeX, badgeY, badgeR);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(
            badgeX, badgeY,
            Graphics.FONT_XTINY,
            count.toString(),
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER
        );
    }

    // Rayo de batería
    function drawLightningIcon(dc as Dc, cx as Number, cy as Number, s as Number) as Void {
        dc.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_TRANSPARENT);
        var pts = [
            [(cx + s * 0.15).toNumber(), (cy - s * 0.5).toNumber()],
            [(cx - s * 0.20).toNumber(), (cy + s * 0.05).toNumber()],
            [cx, (cy + s * 0.05).toNumber()],
            [(cx - s * 0.15).toNumber(), (cy + s * 0.5).toNumber()],
            [(cx + s * 0.20).toNumber(), (cy - s * 0.05).toNumber()],
            [cx, (cy - s * 0.05).toNumber()]
        ];
        dc.fillPolygon(pts);
    }

    // Montaña (pisos subidos / elevación)
    function drawMountainIcon(dc as Dc, cx as Number, cy as Number, s as Number) as Void {
        dc.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_TRANSPARENT);
        var pts = [
            [cx, cy - s / 2],
            [cx - s / 2, cy + s / 2],
            [cx + s / 2, cy + s / 2]
        ];
        dc.fillPolygon(pts);
    }

    // Cronómetro (minutos activos)
    function drawStopwatchIcon(dc as Dc, cx as Number, cy as Number, s as Number) as Void {
        dc.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(2);
        dc.drawCircle(cx, cy, s / 2);
        // Botón arriba
        dc.fillRectangle(cx - 2, cy - s / 2 - 4, 4, 4);
        // Manecilla
        dc.drawLine(cx, cy, cx, cy - s / 2 + 3);
        dc.setPenWidth(1);
    }

// Marcas tipo manecillas de reloj alrededor del borde, con sombreado 3D
// (luz simulada desde arriba-izquierda, sombra hacia abajo-derecha)
function drawTickMarks(dc as Dc, cx as Number, cy as Number, width as Number) as Void {
    var numTicks = 12;
    var outerR = width / 2 - 0;
    var innerR = width / 2 - 30;

    var shadowDx = 2;
    var shadowDy = 1;

    for (var i = 0; i < numTicks; i++) {
        var angle = (i * 2 * Math.PI) / numTicks;
        var sinA = Math.sin(angle);
        var cosA = Math.cos(angle);

        var x1 = cx + outerR * sinA;
        var y1 = cy - outerR * cosA;
        var x2 = cx + innerR * sinA;
        var y2 = cy - innerR * cosA;

        var perpX = cosA;
        var perpY = sinA;

        // Capa 1: sombra oscura, desplazada, la más gruesa (antes penWidth 9 -> hw 4.5)
        drawTickRect(dc, x1, y1, x2, y2, perpX, perpY, 8.0, 0x505050, shadowDx, shadowDy);

        // Capa 2: sombra un poco más oscura (antes penWidth 8 -> hw 4.0)
        drawTickRect(dc, x1, y1, x2, y2, perpX, perpY, 7.5, 0x333333, 1, 1);

        // Capa 3: negro sólido, sin desplazar (antes penWidth 7 -> hw 3.5)
        drawTickRect(dc, x1, y1, x2, y2, perpX, perpY, 7.0, Graphics.COLOR_BLACK, 0, 0);
    }
}

function drawTickRect(dc as Dc, x1 as Float, y1 as Float, x2 as Float, y2 as Float, perpX as Float, perpY as Float, hw as Float, color as Number, dx as Number, dy as Number) as Void {
    dc.setColor(color, Graphics.COLOR_TRANSPARENT);

    var pts = [
        [Math.round(x1 + perpX * hw + dx).toNumber(), Math.round(y1 + perpY * hw + dy).toNumber()],
        [Math.round(x1 - perpX * hw + dx).toNumber(), Math.round(y1 - perpY * hw + dy).toNumber()],
        [Math.round(x2 - perpX * hw + dx).toNumber(), Math.round(y2 - perpY * hw + dy).toNumber()],
        [Math.round(x2 + perpX * hw + dx).toNumber(), Math.round(y2 + perpY * hw + dy).toNumber()]
    ];
    dc.fillPolygon(pts);
}

    // =========================================================
    // SECCIONES DEL WATCH FACE
    // =========================================================

    function drawDateAndInfo(dc as Dc, cx as Number, cy as Number) as Void {
        var now = Time.now();
        var info = Gregorian.info(now, Time.FORMAT_MEDIUM);
        var dateLine = Lang.format("$1$ - $2$ $3$", [info.day_of_week, info.day, info.month]);
        var edgeX = cx - 10; // borde derecho del texto, pegado a la línea

        dc.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_TRANSPARENT);

        dc.drawText(
            edgeX, cy - 34,
            Graphics.FONT_SMALL,
            getTemperatureString(),
            Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER
        );

        dc.drawText(
            edgeX, cy - 12,
            Graphics.FONT_XTINY,
            dateLine,
            Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER
        );
    }

    // Temperatura actual si el dispositivo soporta Toybox.Weather;
    // si no hay dato disponible (o el modelo no lo soporta), muestra "--°"
    function getTemperatureString() as String {
        var conditions = Weather.getCurrentConditions();
        if (conditions != null && conditions.temperature != null) {
            return conditions.temperature.format("%d") + "°";
        }
        return "--°";
    }

    function drawNotifAndHour(dc as Dc, cx as Number, cy as Number) as Void {
        var settings = System.getDeviceSettings();
        var notifCount = settings.notificationCount;
        var edgeX = cx + 30; // borde izquierdo del texto, pegado a la línea

        if (notifCount != null && notifCount > 0) {
            drawEnvelopeIcon(dc, edgeX + 30, cy / 4, 22, 16, notifCount);
        }

        var clockTime = System.getClockTime();
        var hours = clockTime.hour.format("%02d");
        var hourFont = Graphics.FONT_NUMBER_MEDIUM;
        var lh = dc.getFontHeight(hourFont);

        dc.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(
            edgeX, cy - lh / 2,
            hourFont,
            hours,
            Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER
        );
    }

    function drawMinuteAndBattery(dc as Dc, cx as Number, cy as Number, height as Number) as Void {
        var edgeX = cx + 30; // borde izquierdo del texto, pegado a la línea

        var clockTime = System.getClockTime();
        var minutes = clockTime.min.format("%02d");
        var minFont = Graphics.FONT_NUMBER_MEDIUM;
        var lh = dc.getFontHeight(minFont);

        dc.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(
            edgeX, cy + lh / 2,
            minFont,
            minutes,
            Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER
        );

        var stats = System.getSystemStats();
        var battery = stats.battery;
        var label = battery.format("%d") + "%";
        var rowY = (cy + (height - cy) * 0.68).toNumber();
        var iconX = edgeX + 10;

        drawLightningIcon(dc, iconX, rowY, 16);

        dc.setColor(Graphics.COLOR_DK_GREEN, Graphics.COLOR_TRANSPARENT);
        dc.drawText(
            iconX + 14, rowY,
            Graphics.FONT_XTINY,
            label,
            Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER
        );
    }

    function drawMetrics(dc as Dc, cx as Number, cy as Number, height as Number) as Void {
        var info = ActivityMonitor.getInfo();
        var steps = info.steps;
        var floors = info.floorsClimbed;
        var activeMinutes = info.activeMinutesWeek != null ? info.activeMinutesWeek.total : 0;

        var quadHeight = height - cy;
        var rowSpacing = (quadHeight * 0.20).toNumber();
        var startY = (cy + quadHeight * 0.15).toNumber();
        var font = Graphics.FONT_XTINY;
        var edgeX = cx - 10; // borde derecho del texto, pegado a la línea
        var iconX = edgeX - 44;

        dc.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_TRANSPARENT);

        // Fila 1: pasos (sin icono propio todavía, solo texto)
        dc.drawText(
            edgeX, startY,
            font,
            "PASOS " + steps.toString(),
            Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER
        );

        // Fila 2: pisos subidos, con icono de montaña
        drawMountainIcon(dc, iconX, startY + rowSpacing, 14);
        dc.drawText(
            edgeX, startY + rowSpacing,
            font,
            floors.toString(),
            Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER
        );

        // Fila 3: minutos activos, con icono de cronómetro
        drawStopwatchIcon(dc, iconX, startY + rowSpacing * 2, 14);
        dc.drawText(
            edgeX, startY + rowSpacing * 2,
            font,
            activeMinutes.toString(),
            Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER
        );
    }

    function onHide() as Void {
    }

    function onExitSleep() as Void {
    }

    function onEnterSleep() as Void {
    }

}
