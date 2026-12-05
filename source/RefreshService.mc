import Toybox.Application;
import Toybox.Background;
import Toybox.Lang;
import Toybox.System;

// Runs in the background (32 KB) on the temporal event: re-fetches only the glance's station.
(:background)
class RefreshService extends System.ServiceDelegate {

    private var _fetcher as AirData.Fetcher?;

    function initialize() {
        ServiceDelegate.initialize();
    }

    function onTemporalEvent() as Void {
        var g = Storage.getValue(Ui.KEY_GLANCE) as Array?;
        if (g == null || g.size() < 6 || g[5] == null) {
            Background.exit(null); // widget never opened yet: no station to refresh
            return;
        }
        _fetcher = new AirData.Fetcher(method(:onFetched));
        _fetcher.start("OBJECTID=" + g[5], AirData.SUMMARY_FIELDS, AirData.FIELDS);
    }

    function onFetched(code as Number, rows as Array<Array>?) as Void {
        Background.exit(rows != null && rows.size() > 0 ? AirData.summary(rows[0]) : null);
    }
}
