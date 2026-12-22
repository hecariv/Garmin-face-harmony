import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Test;

// Unit tests (compiled only with --unit-test; run with monkeydo -t).
// M1 acceptance: hands within +/-1 deg of the expected angle.

(:test)
function handAnglesTest(logger as Logger) as Boolean {
    var g = new Geometry();
    g.build(454, 454);
    // [hour, minute, expected hour-hand deg, expected minute-hand deg]
    var cases = [
        [0, 0, 0.0, 0.0], [3, 0, 90.0, 0.0], [6, 30, 195.0, 180.0],
        [9, 45, 292.5, 270.0], [11, 59, 359.5, 354.0], [23, 59, 359.5, 354.0]
    ];
    for (var i = 0; i < cases.size(); i++) {
        var c = cases[i];
        var h = c[0] as Number;
        var m = c[1] as Number;
        var ha = ((h % 12) * 60 + m) * Math.PI / 360.0;
        var ma = m * Math.PI / 30.0;
        g.rotate(g.HOUR_BODY, g.hourPts, Math.sin(ha).toFloat(), Math.cos(ha).toFloat(), g.cx, g.cy);
        g.rotate(g.MIN_BODY, g.minPts, Math.sin(ma).toFloat(), Math.cos(ma).toFloat(), g.cx, g.cy);
        // Tip is point index g.TIP of each body shape.
        var hd = GeoTestUtil.tipAngle(g.hourPts[g.TIP], g.cx, g.cy);
        var md = GeoTestUtil.tipAngle(g.minPts[g.TIP], g.cx, g.cy);
        logger.debug(Lang.format("$1$:$2$ hour=$3$ min=$4$", [h, m, hd, md]));
        if (GeoTestUtil.angleDiff(hd, c[2] as Float) > 1.0 || GeoTestUtil.angleDiff(md, c[3] as Float) > 1.0) {
            return false;
        }
    }
    return true;
}

(:test)
function slotsInSafeAreaTest(logger as Logger) as Boolean {
    var g = new Geometry();
    g.build(454, 454);
    for (var i = 0; i < 6; i++) {
        var p = g.slots[i];
        var dx = (p[0] as Number) - g.cx;
        var dy = (p[1] as Number) - g.cy;
        // Anchor plus a 20 px icon half extent must stay inside r=213
        // (>= 6% from the bezel, F-V3; values run inward from the icon).
        var r = Math.sqrt(dx * dx + dy * dy) + 20;
        logger.debug("slot " + i + " r=" + r);
        if (r > 213) {
            return false;
        }
    }
    return true;
}

(:test)
function burnInShiftTest(logger as Logger) as Boolean {
    var g = new Geometry();
    for (var m = 0; m < 60; m++) {
        if (g.shiftX(m).abs() > 4 || g.shiftY(m).abs() > 4) {
            return false;
        }
    }
    return true;
}

(:test)
function metricsNeverNullTest(logger as Logger) as Boolean {
    for (var id = 0; id <= 9; id++) {
        var s = Metrics.text(id);
        if (s.length() == 0) {
            return false;
        }
    }
    return true;
}

(:test)
class GeoTestUtil {
    static function tipAngle(p as Point2D, cx as Number, cy as Number) as Float {
        var dx = (p[0] as Number) - cx;
        var dy = cy - (p[1] as Number);
        var deg = Math.toDegrees(Math.atan2(dx, dy)).toFloat();
        return deg < 0 ? deg + 360.0 : deg;
    }

    static function angleDiff(a as Float, b as Float) as Float {
        var d = (a - b).abs();
        return d > 180.0 ? 360.0 - d : d;
    }
}
