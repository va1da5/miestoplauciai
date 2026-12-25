import Toybox.Application;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Test;
import Toybox.Time;

// Renders the main view and builds both menus against a known one-station cache.
(:test)
function mainViewRenders(logger as Logger) as Boolean {
    var saved = Storage.getValue(AirData.KEY_STATIONS);
    var r = testRow("Vilniaus Joachimo Lelevelio inžinerijos gimnazija", 54.7057d, 25.2991d, Time.now().value());
    r[AirData.PM25] = 12.0;
    r[AirData.NO2] = 30.0;
    r[AirData.PM25_NOW] = 14.0;
    r[AirData.NO2_NOW] = 28.0;
    Storage.setValue(AirData.KEY_STATIONS, [r]);

    var view = new MiestoPlauciaiApp().getInitialView()[0] as MainView;
    view.onShow();
    view.onUpdate(testDc());
    new StationMenu();
    new SettingsMenu();

    // Trend view: loading, then all three pages from one response with a gap; paging limits
    var dc = testDc();
    trendCache = null;
    var trend = new TrendView(439, "Test", 0);
    trend.onUpdate(dc);
    var t = new [TREND_FIELDS.size()];
    for (var i = 4; i < t.size(); i++) {
        t[i] = i * 1.5;
    }
    t[5] = null; // stations without 10-minute averages
    trend.onFetched(200, [t]);
    trend.onUpdate(dc);
    Test.assert(trend.turn(1));   // PM10
    trend.onUpdate(dc);
    Test.assert(trend.turn(1));   // PM1
    trend.onUpdate(dc);
    Test.assert(!trend.turn(1));  // past PM1: back to main
    Test.assert(new TrendView(439, "Test", 0).turn(-1) == false); // before PM2.5: back to main
    Test.assertEqual(trendCache[0], 439); // second view reused the response
    Test.assertEqual(TrendView.format(3.46), "3.5");
    Test.assertEqual(TrendView.format(21.2), "21");
    Test.assertEqual(TrendView.format(null), "--");

    Storage.setValue(AirData.KEY_STATIONS, saved);
    return true;
}

// Offscreen Dc: CIQ 4+ devices (fenix 7) create bitmaps through the graphics pool
function testDc() as Graphics.Dc {
    var opts = { :width => 260, :height => 260 };
    if (Graphics has :createBufferedBitmap) {
        return Graphics.createBufferedBitmap(opts).get().getDc();
    }
    return new Graphics.BufferedBitmap(opts).getDc();
}
