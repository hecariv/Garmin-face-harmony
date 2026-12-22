import Toybox.Lang;

// Visual presets for the reference design (authorized reproduction, see
// ARCHITECTURE.md D11). One shared renderer draws every preset; a preset is
// only data: a palette plus a few style flags. AOD never uses these: it is
// always black with the fixed AOD colors in the view.
// The active preset is a code constant until M4 adds the setting; ids are
// stable and must never be renumbered. Only preset GREEN is defined until
// the first variant is approved; the remaining variants are added then.
module Theme {

    enum {
        GREEN = 0
    }

    // Palette field order.
    enum {
        DIAL = 0,      // dial face
        RIM = 1,       // outer rim band
        SHADOW = 2,    // deepest tone of the face's inner shadow
        INK = 3,       // digits, values, date, bar indices
        ICON_BIG = 4,  // large weather icon strokes
        ICON = 5,      // field icons, envelope, badge
        RULE = 6,      // crosshair lines
        HAND = 7,      // hour and minute hand frames
        SECONDS = 8,   // seconds hand and hub
        WARN = 9       // low battery
    }

    // Style flag order.
    enum {
        F_SECONDS = 0  // 1 = seconds hand in high-power mode (never in AOD)
    }

    const PALETTES = [
        // GREEN: sampled from the reference preview's large green dial.
        [0xA4E19B, 0xA5EA9E, 0x4A6447, 0x080C08, 0x56595A, 0x2A2F2A,
         0x4A4E4A, 0x000000, 0xFFFFFF, 0xA51D1D]
    ];

    const FLAGS = [
        [1]
    ];

    // Returns the palette for `id`, falling back to GREEN for unknown ids
    // (Config.load() in M4 validates; this is the last line of defence).
    function palette(id as Number) as Array<Number> {
        return PALETTES[valid(id)] as Array<Number>;
    }

    function flag(id as Number, f as Number) as Boolean {
        return ((FLAGS[valid(id)] as Array<Number>)[f]) == 1;
    }

    function valid(id as Number) as Number {
        return (id < 0 || id >= PALETTES.size()) ? GREEN : id;
    }
}
