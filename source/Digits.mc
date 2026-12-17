import Toybox.Graphics;
import Toybox.Lang;

// Garmin's number fonts give every digit the same width, so a thin "1" sits in
// the middle of a wide slot and leaves a visible gap beside it. These draw a
// number one character at a time with a narrower slot for "1", so the spacing
// looks even. Used by the glance and the main page.
(:glance)
module Digits {
    const ONE = 0.64;   // the slot for "1", as a share of its normal width

    function width(dc as Dc, text as String, font as Graphics.FontType) as Number {
        var total = 0;
        for (var i = 0; i < text.length(); i++) {
            total += slot(dc, text.substring(i, i + 1) as String, font);
        }
        return total;
    }

    // x is the left edge, or the right edge when rightAligned; y is the
    // vertical centre.
    function draw(dc as Dc, x as Numeric, y as Numeric, text as String, font as Graphics.FontType, rightAligned as Boolean) as Void {
        var cx = rightAligned ? x - width(dc, text, font) : x;
        var just = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        for (var i = 0; i < text.length(); i++) {
            var ch = text.substring(i, i + 1) as String;
            var sw = slot(dc, ch, font);
            dc.drawText(cx + sw / 2, y, font, ch, just);
            cx += sw;
        }
    }

    function slot(dc as Dc, ch as String, font as Graphics.FontType) as Number {
        var w = dc.getTextWidthInPixels(ch, font);
        return "1".equals(ch) ? (w * ONE).toNumber() : w;
    }
}
