import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;

// Static geometry for the dial, built once in onLayout (AGENTS.md rule 5).
// Nothing in here is recomputed in onUpdate: onUpdate only rotates the hand
// shapes into preallocated point arrays.
//
// Reference layout (authorized reproduction, ARCHITECTURE.md D11), measured
// on the official preview scaled to 454 px: recessed dial with an inner
// shadow, a lighter outer rim, twelve bar indices crossing the rim, a
// crosshair through the pivot; weather and date in the upper left, three
// data rows in the lower left, hours over minutes on the right with a
// notification field above and battery below.
class Geometry {

    var cx as Number = 227;
    var cy as Number = 227;
    var radius as Number = 227;

    // Dial: face radius (inside the rim), gap circle cut through the bars
    // where face and rim meet, crosshair half-length.
    var faceR as Number = 212;
    var gapR as Number = 215;
    var gapPen as Number = 3;
    var ruleR as Number = 170;

    // Inner shadow: SHADE_STEPS filled circles, outermost (darkest) first,
    // each shifted down and shrunk so it stays inside the face: the shadow
    // is deep at 12 and absent at 6.
    const SHADE_STEPS = 40;
    var shadeY as Array<Number> = [] as Array<Number>;
    var shadeR as Array<Number> = [] as Array<Number>;

    // Twelve bar indices, 4 corners each, plus two soft drop-shadow quads per
    // bar (wide and faint, tight and darker), offset down-right and ending
    // inside the face so the shadow never lands on the rim.
    var bars as Array<Array<Point2D> > = [] as Array<Array<Point2D> >;
    var barShadowA as Array<Array<Point2D> > = [] as Array<Array<Point2D> >;
    var barShadowB as Array<Array<Point2D> > = [] as Array<Array<Point2D> >;
    var barMid as Array<Point2D> = [] as Array<Point2D>;   // sample point on the face, per bar

    // Six data slot anchors (icon centres; the weather slot is the centre
    // of the large weather icon). Order: 0 weather, 1 top right,
    // 2/3/4 left rows top to bottom, 5 battery.
    var slots as Array<Point2D> = [] as Array<Point2D>;
    var valueX as Number = 137;     // left edge of the left-row values
    var tempX as Number = 62;       // left edge of the temperature
    var tempBase as Number = 177;   // text baselines
    var dateX as Number = 129;      // centre of the date line
    var dateBase as Number = 217;
    var hourX as Number = 248;      // left edge of hours and minutes
    var hourBase as Number = 210;
    var minBase as Number = 316;
    var rowBase as Number = 10;     // value baseline below the icon centre
    var battX as Number = 286;      // left edge of the battery value

    // AOD rows (unchanged AOD layout).
    var timeY as Number = 169;
    var dateY as Number = 109;
    var aodBatteryY as Number = 357;

    // Hands in local coordinates, flat [across, along, ...] with "along"
    // pointing from the pivot to the tip. *_BODY is the hand's outline
    // (point TIP is the centre of the flat tip; AOD draws it as an
    // outline). *_PARTS are the four filled quads of the open-frame hand
    // in active mode: solid base with tail, solid tip, left and right rail;
    // the slot between the rails stays open so the dial and digits show
    // through, as on the reference.
    const TIP = 3;
    const HOUR_BODY = [-7, -32, 7, -32, 7, 122, 0, 122, -7, 122];
    const HOUR_PARTS = [
        -7, -32, 7, -32, 7, 47, -7, 47,
        -7, 113, 7, 113, 7, 122, -7, 122,
        -7, 47, -2.5, 47, -2.5, 113, -7, 113,
        2.5, 47, 7, 47, 7, 113, 2.5, 113
    ];
    const MIN_BODY = [-6, -36, 6, -36, 6, 178, 0, 178, -6, 178];
    const MIN_PARTS = [
        -6, -36, 6, -36, 6, 53, -6, 53,
        -6, 170, 6, 170, 6, 178, -6, 178,
        -6, 53, -2.5, 53, -2.5, 170, -6, 170,
        2.5, 53, 6, 53, 6, 170, 2.5, 170
    ];
    const SEC_LEN = 196;
    const SEC_TAIL = 55;
    const SEC_TAIL_START = 12;
    const SEC_TAIL_HALF = 4;
    const HUB_R = 8;
    const SHADOW_DX = 3;     // hand drop shadow offset (active only)
    const SHADOW_DY = 4;

    // Rotated hand points, preallocated and rewritten in place.
    var hourPts as Array<Point2D>;
    var minPts as Array<Point2D>;
    var hourParts as Array<Array<Point2D> >;
    var minParts as Array<Array<Point2D> >;
    var hourShadow as Array<Array<Point2D> >;
    var minShadow as Array<Array<Point2D> >;

    // AOD burn-in shift cycle (F-A4): at most 4 px from the rest position.
    const SHIFT = [0, 0, 3, 0, 3, 3, 0, 3, -3, 3, -3, 0, -3, -3, 0, -3, 3, -3];

    function initialize() {
        hourPts = newPoints(5);
        minPts = newPoints(5);
        hourShadow = [newPoints(4), newPoints(4), newPoints(4), newPoints(4)] as Array<Array<Point2D> >;
        minShadow = [newPoints(4), newPoints(4), newPoints(4), newPoints(4)] as Array<Array<Point2D> >;
        hourParts = [newPoints(4), newPoints(4), newPoints(4), newPoints(4)] as Array<Array<Point2D> >;
        minParts = [newPoints(4), newPoints(4), newPoints(4), newPoints(4)] as Array<Array<Point2D> >;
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
        var u = radius / 227.0; // scale from the 454 px reference

        faceR = sc(212, u);
        gapR = sc(215, u);
        gapPen = sc(3, u) < 2 ? 2 : sc(3, u);
        ruleR = sc(170, u);

        // Shadow fit on the reference: the lit area ends 150 px above the
        // pivot and ~178 px to the sides (final circle offset 31, r 181).
        shadeY = new Array<Number>[SHADE_STEPS];
        shadeR = new Array<Number>[SHADE_STEPS];
        for (var k = 0; k < SHADE_STEPS; k++) {
            var t = k.toFloat() / (SHADE_STEPS - 1);
            shadeY[k] = cy + Math.round(31 * u * t).toNumber();
            shadeR[k] = Math.round((212 - 31 * t) * u).toNumber();
        }

        bars = new Array<Array<Point2D> >[12];
        barShadowA = new Array<Array<Point2D> >[12];
        barShadowB = new Array<Array<Point2D> >[12];
        barMid = new Array<Point2D>[12];
        var bIn = 179 * u;
        var bOut = 224 * u;
        var sOut = 211 * u;   // shadows stop inside the face
        var bw = 6.5 * u;
        var ax = sc(3, u);
        var ay = sc(4, u);
        var bx = sc(2, u);
        var by = sc(2, u);
        for (var i = 0; i < 12; i++) {
            var a = i * Math.PI / 6.0;
            var s = Math.sin(a);
            var c = Math.cos(a);
            bars[i] = [
                xy(-bw, bIn, s, c), xy(bw, bIn, s, c),
                xy(bw, bOut, s, c), xy(-bw, bOut, s, c)
            ] as Array<Point2D>;
            barShadowA[i] = shifted([
                xy(-bw, bIn, s, c), xy(bw, bIn, s, c),
                xy(bw, sOut, s, c), xy(-bw, sOut, s, c)
            ] as Array<Point2D>, ax, ay);
            barShadowB[i] = shifted([
                xy(-bw, bIn, s, c), xy(bw, bIn, s, c),
                xy(bw, sOut, s, c), xy(-bw, sOut, s, c)
            ] as Array<Point2D>, bx, by);
            barMid[i] = xy(0.0, 195 * u, s, c);
        }

        slots = [
            pt(-56, -95, u),   // 0 weather icon (temperature left of it)
            pt(50, -122, u),   // 1 top right field
            pt(-123, 20, u),   // 2 left top
            pt(-123, 68, u),   // 3 left middle
            pt(-123, 116, u),  // 4 left bottom
            pt(32, 116, u)     // 5 battery
        ] as Array<Point2D>;
        valueX = cx - sc(91, u);
        tempX = cx - sc(165, u);
        tempBase = cy - sc(50, u);
        dateX = cx - sc(98, u);
        dateBase = cy - sc(10, u);
        hourX = cx + sc(21, u);
        hourBase = cy - sc(17, u);
        minBase = cy + sc(89, u);
        rowBase = sc(10, u);
        battX = cx + sc(59, u);

        timeY = cy - sc(58, u);
        dateY = cy - sc(118, u);
        aodBatteryY = cy + sc(130, u);
    }

    private function sc(v as Number, u as Float) as Number {
        return Math.round(v * u).toNumber();
    }

    private function pt(dx as Number, dy as Number, u as Float) as Point2D {
        return [cx + sc(dx, u), cy + sc(dy, u)] as Point2D;
    }

    // Translate a quad by a screen-space offset (shadows fall down-right
    // whatever the bar's angle).
    private function shifted(q as Array<Point2D>, dx as Number, dy as Number) as Array<Point2D> {
        for (var i = 0; i < q.size(); i++) {
            q[i] = [(q[i][0] as Number) + dx, (q[i][1] as Number) + dy] as Point2D;
        }
        return q;
    }

    private function xy(w as Float, l as Float, s as Float, c as Float) as Point2D {
        return [Math.round(cx + l * s + w * c).toNumber(),
                Math.round(cy - l * c + w * s).toNumber()] as Point2D;
    }

    // Rotate a local shape into `out` around (px, py). s/c = sin/cos of the
    // clockwise angle from 12 o'clock. No allocation.
    function rotate(shape as Array<Numeric>, out as Array<Point2D>, s as Float, c as Float,
                    px as Number, py as Number) as Void {
        rotateAt(shape, 0, out, s, c, px, py);
    }

    // Same, reading the shape from point index `start`.
    function rotateAt(shape as Array<Numeric>, start as Number, out as Array<Point2D>,
                      s as Float, c as Float, px as Number, py as Number) as Void {
        var n = out.size();
        for (var i = 0; i < n; i++) {
            var w = shape[(start + i) * 2];
            var l = shape[(start + i) * 2 + 1];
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
