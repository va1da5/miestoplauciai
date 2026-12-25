import Toybox.Application;
import Toybox.Communications;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Position;
import Toybox.WatchUi;

class MainView extends WatchUi.View {

    private var _fetcher as AirData.Fetcher?;
    private var _code as Number? = null; // null = request in flight

    // Fetch once per widget open (not in onShow, which also runs when returning from the station list)
    function initialize() {
        View.initialize();
        _fetcher = new AirData.Fetcher(method(:onFetched));
        _fetcher.start("1=1", AirData.FIELDS, AirData.FIELDS);
        Settings.scheduleRefresh(); // idempotent; registers the glance refresh after install
    }

    // Runs on open and on return from the menus. Always ask for a new fix: the last known
    // position is kept indefinitely, so it is only good to show until the fix arrives.
    function onShow() as Void {
        Position.enableLocationEvents(Position.LOCATION_ONE_SHOT, method(:onPosition));
    }

    function onPosition(info as Position.Info) as Void {
        AirData.refreshGlance();
        WatchUi.requestUpdate();
    }

    function onFetched(code as Number, rows as Array<Array>?) as Void {
        if (rows != null) {
            try {
                Storage.setValue(AirData.KEY_STATIONS, rows);
                AirData.refreshGlance();
            } catch (e) {
                code = -1; // object store full: keep showing the old cache
            }
        }
        _code = code;
        WatchUi.requestUpdate();
    }

    function onUpdate(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w / 2;
        var j = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();

        var row = AirData.currentStation();
        if (row == null) {
            dc.drawText(cx, h / 2 - 20, Graphics.FONT_SMALL, WatchUi.loadResource(Rez.Strings.AppName), j);
            dc.drawText(cx, h / 2 + 20, Graphics.FONT_TINY, WatchUi.loadResource(Rez.Strings.NoData), j);
            dc.drawText(cx, h * 3 / 4, Graphics.FONT_XTINY, requestStatus(_code), j);
            return;
        }

        // Band header: colour and verdict, request status above it
        var band = Eaqi.band(row);
        dc.setColor(Ui.bandColor(band), Ui.bandColor(band));
        dc.fillRectangle(0, 0, w, h * 36 / 100);
        dc.setColor(Ui.bandTextColor(band), Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, h * 12 / 100, Graphics.FONT_XTINY, requestStatus(_code), j);
        dc.drawText(cx, h * 25 / 100, Graphics.FONT_MEDIUM, Ui.bandName(band), j);

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        var pos = AirData.position();
        var dist = pos == null ? "" : " · " + AirData.distanceText(pos, row);
        dc.drawText(cx, h * 43 / 100, Graphics.FONT_XTINY,
            Ui.fit(dc, row[AirData.NAME] as String, Graphics.FONT_XTINY,
                w * 80 / 100 - dc.getTextWidthInPixels(dist, Graphics.FONT_XTINY)) + dist, j);

        // Readings older than an hour are drawn grey
        var seen = row[AirData.SEEN] as Number?;
        dc.setColor(Ui.isStale(seen) ? Graphics.COLOR_LT_GRAY : Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        var main = AirData.headline(row);
        dc.drawText(cx, h * 58 / 100, Graphics.FONT_NUMBER_MEDIUM, Ui.num(main[1]), j);
        dc.drawText(cx, h * 71 / 100, Graphics.FONT_XTINY, main[0] as String, j);

        // The other pollutants the station measures, latest readings
        var others = "";
        var labels = ["PM2.5", "PM10", "NO2", "O3"];
        var keys = [AirData.PM25_NOW, AirData.PM10_NOW, AirData.NO2_NOW, AirData.O3_NOW];
        for (var i = 0; i < keys.size(); i++) {
            if (row[keys[i]] != null && !labels[i].equals(main[0])) {
                others += (others.length() > 0 ? "  " : "") + labels[i] + " " + Ui.num(row[keys[i]]);
            }
        }
        dc.drawText(cx, h * 80 / 100, Graphics.FONT_XTINY, others, j);

        var meta = Ui.ageText(seen);
        if (row[AirData.HUM] != null) {
            meta = Ui.num(row[AirData.HUM]) + "%  " + meta;
        }
        if (row[AirData.TEMP] != null) {
            meta = Ui.num(row[AirData.TEMP]) + "°C  " + meta;
        }
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, h * 89 / 100, Graphics.FONT_XTINY, meta, j);
    }

}

// Request state for display: null = in flight
function requestStatus(code as Number?) as String {
    if (code == null) {
        return WatchUi.loadResource(Rez.Strings.Loading) as String;
    }
    if (code == 200) {
        return "";
    }
    if (code == Communications.BLE_CONNECTION_UNAVAILABLE) {
        return WatchUi.loadResource(Rez.Strings.NoPhone) as String;
    }
    if (code == Communications.NETWORK_REQUEST_TIMED_OUT) {
        return WatchUi.loadResource(Rez.Strings.TimedOut) as String;
    }
    return Lang.format(WatchUi.loadResource(Rez.Strings.ErrorFmt) as String, [code]);
}

// START opens the settings; UP/DOWN cycle Main -> PM2.5 -> PM10 -> PM1 -> Main. On a fenix 6 with
// glances off UP/DOWN belong to the widget loop, so the trends are also the first settings item.
class MainDelegate extends WatchUi.BehaviorDelegate {

    function initialize() {
        BehaviorDelegate.initialize();
    }

    function onSelect() as Boolean {
        WatchUi.pushView(new SettingsMenu(), new SettingsMenuDelegate(), WatchUi.SLIDE_LEFT);
        return true;
    }

    function onMenu() as Boolean {
        return onSelect();
    }

    function onNextPage() as Boolean {
        return openTrends(0, WatchUi.SLIDE_UP);
    }

    function onPreviousPage() as Boolean {
        return openTrends(TREND_LABELS.size() - 1, WatchUi.SLIDE_DOWN);
    }
}

// Opens the trend view on `page` for the shown station; false if there is none yet
function openTrends(page as Number, transition as WatchUi.SlideType) as Boolean {
    var row = AirData.currentStation();
    if (row == null) {
        return false;
    }
    var view = new TrendView(row[AirData.ID], row[AirData.NAME] as String, page);
    WatchUi.pushView(view, new TrendDelegate(view), transition);
    return true;
}
