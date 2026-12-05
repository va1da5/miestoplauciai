import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// Glance has a 32 KB memory limit: it must only read cached values, never fetch/parse.
(:glance)
class AirGlanceView extends WatchUi.GlanceView {

    function initialize() {
        GlanceView.initialize();
    }

    function onUpdate(dc as Dc) as Void {
        var h = dc.getHeight();
        var w = dc.getWidth();
        var j = Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER;
        var font = Graphics.FONT_GLANCE;
        var g = Storage.getValue(Ui.KEY_GLANCE) as Array?;

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        if (g == null || g.size() < 6) { // nothing yet, or a summary from an older version
            dc.drawText(0, h / 2, font, WatchUi.loadResource(Rez.Strings.GlanceEmpty), j);
            return;
        }
        var name = g[0] as String;
        var band = g[1] as Number?;

        dc.setColor(Ui.bandColor(band), Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(0, 0, 6, h);

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(12, h / 4, font, Ui.bandName(band) + " · " + g[2] + " " + Ui.num(g[3]), j);
        var age = " · " + Ui.ageText(g[4] as Number?);
        var nameW = w - 12 - dc.getTextWidthInPixels(age, font);
        dc.drawText(12, h * 3 / 4, font, Ui.fit(dc, name, font, nameW) + age, j);
    }
}
