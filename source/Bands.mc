import Toybox.Lang;

// The five official Thai 2023 PM2.5 bands (24-hour, ug/m3), with short labels.
// Cut-offs use <=, so exactly 15, 25, 37.5 and 75 fall in the lower band.
(:glance, :background)
module Bands {
    const COLOURS = [0x4FC3F7, 0x4CAF50, 0xF5D000, 0xF28C28, 0xE53935];
    const LABELS = ["Very good", "Good", "Moderate", "Caution", "Unhealthy"];
    const LIMITS = [15.0, 25.0, 37.5, 75.0];

    function indexOf(v as Numeric) as Number {
        for (var i = 0; i < LIMITS.size(); i++) {
            if (v <= LIMITS[i]) {
                return i;
            }
        }
        return LIMITS.size();
    }
}
