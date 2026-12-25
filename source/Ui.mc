import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Time;
import Toybox.WatchUi;

// Shared by the main view, the glance and the background, so everything here must stay small.
(:glance :background)
module Ui {

    // AirData.summary() of the shown station: the glance cannot afford to load all stations
    const KEY_GLANCE = "glance";

    // EEA band colours snapped to the Fenix 6's 64-colour palette (channels 00/55/AA/FF), so no dithering
    const BAND_COLORS = [0x55FFFF, 0x55AAAA, 0xFFFF55, 0xFF5555, 0xAA0055, 0x5500AA];

    function bandColor(band as Number?) as Number {
        return band == null ? Graphics.COLOR_DK_GRAY : BAND_COLORS[band] as Number;
    }

    // Text drawn on top of the band colour: the two darkest bands need white
    function bandTextColor(band as Number?) as Number {
        return (band == null || band >= 4) ? Graphics.COLOR_WHITE : Graphics.COLOR_BLACK;
    }

    function bandName(band as Number?) as String {
        if (band == null) {
            return "";
        }
        var ids = [Rez.Strings.Band0, Rez.Strings.Band1, Rez.Strings.Band2,
                   Rez.Strings.Band3, Rez.Strings.Band4, Rez.Strings.Band5];
        return WatchUi.loadResource(ids[band]) as String;
    }

    function ageText(seen as Number?) as String {
        if (seen == null) {
            return "";
        }
        var s = Time.now().value() - seen;
        if (s < 3600) {
            return Lang.format(WatchUi.loadResource(Rez.Strings.AgeMin) as String, [s < 0 ? 0 : s / 60]);
        }
        if (s < 86400) {
            return Lang.format(WatchUi.loadResource(Rez.Strings.AgeHour) as String, [s / 3600]);
        }
        return Lang.format(WatchUi.loadResource(Rez.Strings.AgeDay) as String, [s / 86400]);
    }

    function isStale(seen as Number?) as Boolean {
        return seen == null || Time.now().value() - seen > 3600;
    }

    function isNum(v) as Boolean {
        return v instanceof Number || v instanceof Float || v instanceof Double || v instanceof Long;
    }

    function num(v) as String {
        return isNum(v) ? v.format("%.0f") : "--";
    }

    // Cut text with an ellipsis so it fits in width pixels
    function fit(dc as Dc, text as String, font as FontType, width as Number) as String {
        if (dc.getTextWidthInPixels(text, font) <= width) {
            return text;
        }
        while (text.length() > 1 && dc.getTextWidthInPixels(text + "…", font) > width) {
            text = text.substring(0, text.length() - 1) as String;
        }
        return text + "…";
    }
}
