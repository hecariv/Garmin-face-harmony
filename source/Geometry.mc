import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;

// Static geometry for the dial, built once in onLayout (AGENTS.md rule 5).
// Nothing in here is recomputed in onUpdate: onUpdate only rotates the two
// (or three) hand outlines into preallocated point arrays.
class Geometry {

    var cx as Number = 227;
    var cy as Number = 227;
    var radius as Number = 227;

    // Hour markers: 12 quads (index 0 = 12 o'clock). Minute ticks: 60 line
    // segments stored flat as [x1, y1, x2, y2] (hour positions included but
    // skipped when drawing).
    var hourMarks as Array<Array<Point2D> > = [] as Array<Array<Point2D> >;
    var minuteTicks as Array<Number> = [] as Array<Number>;
    var ringR as Number = 190;

    // Six data slot anchors (centre of each slot), plus the digital time and
    // date anchors. Order: 0 top, 1 left, 2 right, 3 lower left,
    // 4 lower right, 5 bottom.
    var slots as Array<Point2D> = [] as Array<Point2D>;
    var timeY as Number = 150;
    var dateY as Number = 200;

    // Hand outlines in local coordinates, flat [across, along, ...] with
    // "along" pointing from the pivot to the tip. Halo = same shape grown by
    // ~3 px, drawn in the background color to separate hands from digits.
    const HOUR_SHAPE = [-6, -20, 6, -20, 8, 78, 0, 118, -8, 78];
    const HOUR_HALO  = [-9, -23, 9, -23, 11, 78, 0, 123, -11, 78];
    const MIN_SHAPE  = [-5, -24, 5, -24, 6, 150, 0, 184, -6, 150];
    const MIN_HALO   = [-8, -27, 8, -27, 9, 150, 0, 189, -9, 150];
    const MIN_TIP    = [-6, 150, 0, 184, 6, 150];

    // Rotated hand points, preallocated and rewritten in place.
    var hourPts as Array<Point2D>;
    var hourHalo as Array<Point2D>;
    var minPts as Array<Point2D>;
    var minHalo as Array<Point2D>;
    var minTip as Array<Point2D>;

    // AOD burn-in shift cycle (F-A4): at most 4 px from the rest position.
    const SHIFT = [0, 0, 3, 0, 3, 3, 0, 3, -3, 3, -3, 0, -3, -3, 0, -3, 3, -3];

    function initialize() {
        hourPts = newPoints(5);
        hourHalo = newPoints(5);
        minPts = newPoints(5);
        minHalo = newPoints(5);
        minTip = newPoints(3);
    }

    private function newPoints(n as Number) as Array<Point2D> {
        var a = new Array<Point2D>[n];
        for (var i = 0; i < n; i++) {
            a[i] = [0, 0] as Point2D;
        }
        return a;
    }

    // Build everything that depends only on the screen size.
    function build(w as Number, h as Number) as Void {
        cx = w / 2;
        cy = h / 2;
        radius = (w < h ? w : h) / 2;
        var u = radius / 227.0; // scale from the 454 px reference design

        var outer = radius - (6 * u).toNumber();
        var hourIn = radius - (30 * u).toNumber();
        var minIn = radius - (14 * u).toNumber();
        ringR = radius - (38 * u).toNumber();

        hourMarks = new Array<Array<Point2D> >[12];
        minuteTicks = new Array<Number>[240];
        for (var i = 0; i < 60; i++) {
            var a = i * Math.PI / 30.0;
            var s = Math.sin(a);
            var c = Math.cos(a);
            minuteTicks[i * 4] = (cx + outer * s).toNumber();
            minuteTicks[i * 4 + 1] = (cy - outer * c).toNumber();
            minuteTicks[i * 4 + 2] = (cx + minIn * s).toNumber();
            minuteTicks[i * 4 + 3] = (cy - minIn * c).toNumber();
            if (i % 5 == 0) {
                // 12 o'clock marker is wider; the quarter markers slightly too.
                var hw = (i == 0) ? 5.0 : ((i % 15 == 0) ? 3.5 : 2.5);
                hw = hw * u;
                hourMarks[i / 5] = [
                    [Math.round(cx + outer * s + hw * c).toNumber(), Math.round(cy - outer * c + hw * s).toNumber()],
                    [Math.round(cx + outer * s - hw * c).toNumber(), Math.round(cy - outer * c - hw * s).toNumber()],
                    [Math.round(cx + hourIn * s - hw * c).toNumber(), Math.round(cy - hourIn * c - hw * s).toNumber()],
                    [Math.round(cx + hourIn * s + hw * c).toNumber(), Math.round(cy - hourIn * c + hw * s).toNumber()]
                ] as Array<Point2D>;
            }
        }

        // Slot anchors and text rows, scaled from the 454 px design. All
        // stay within radius 190 (F-V3 safe area: >= 6% from the bezel).
        slots = [
            pt(0, -130, u),   // 0 top
            pt(-124, 16, u),  // 1 left
            pt(124, 16, u),   // 2 right
            pt(-80, 94, u),   // 3 lower left
            pt(80, 94, u),    // 4 lower right
            pt(0, 146, u)     // 5 bottom
        ] as Array<Point2D>;
        timeY = cy - (76 * u).toNumber();
        dateY = cy - (28 * u).toNumber();
    }

    private function pt(dx as Number, dy as Number, u as Float) as Point2D {
        return [cx + (dx * u).toNumber(), cy + (dy * u).toNumber()] as Point2D;
    }

    // Rotate a local shape into `out` around (px, py). s/c = sin/cos of the
    // clockwise angle from 12 o'clock. No allocation.
    function rotate(shape as Array<Number>, out as Array<Point2D>, s as Float, c as Float,
                    px as Number, py as Number) as Void {
        var n = out.size();
        for (var i = 0; i < n; i++) {
            var w = shape[i * 2];
            var l = shape[i * 2 + 1];
            var p = out[i];
            p[0] = Math.round(px + l * s + w * c).toNumber();
            p[1] = Math.round(py - l * c + w * s).toNumber();
        }
    }

    // Burn-in offset for the given minute (x, y), or 0 when not required.
    function shiftX(minute as Number) as Number {
        return SHIFT[(minute % 9) * 2];
    }

    function shiftY(minute as Number) as Number {
        return SHIFT[(minute % 9) * 2 + 1];
    }
}
