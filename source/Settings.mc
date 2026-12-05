import Toybox.Application;
import Toybox.Background;
import Toybox.Lang;
import Toybox.Time;

// On-watch settings, kept in Application.Storage.
(:background)
module Settings {

    const AUTO = "auto";                // true: nearest station; false: favourite station
    const SKIP_OFFLINE = "skipOffline"; // nearest ignores readings older than 1 h
    const MAX_KM = "maxKm";             // nearest only within this distance, else favourite; 0 = no limit
    const HEADLINE = "headline";        // index into AirData.HEADLINE_KEYS
    const REFRESH = "refreshMin";       // glance background refresh, minutes; 0 = off

    const KM_CHOICES = [0, 1, 3, 5];
    const REFRESH_CHOICES = [0, 15, 30, 60]; // background events need at least 5 min

    const DEFAULTS = { AUTO => true, SKIP_OFFLINE => true, MAX_KM => 0, HEADLINE => 0, REFRESH => 30 };

    function get(key as String) {
        var v = Storage.getValue(key);
        return v == null ? DEFAULTS[key] : v;
    }

    function set(key as String, value) as Void {
        try {
            Storage.setValue(key, value);
        } catch (e) {
            return; // object store full: keep the previous value
        }
        if (key.equals(REFRESH)) {
            scheduleRefresh();
        }
    }

    function scheduleRefresh() as Void {
        var minutes = get(REFRESH) as Number;
        if (minutes > 0) {
            Background.registerForTemporalEvent(new Time.Duration(minutes * 60));
        } else {
            Background.deleteTemporalEvent();
        }
    }
}
