import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Time;
import Toybox.WatchUi;

// Row layout of the trend query: the common first four fields (see AirData.parse), then
// for each particle size the latest reading and its 10 min / 1 h / 6 h / 24 h averages.
const TREND_FIELDS = [
    "name", "latitude", "longitude", "last_seen",
    "pm2_5", "pm2_5_10minutes", "pm2_5_60minutes", "pm2_5_6hours", "pm2_5_24hours",
    "pm10", "pm10_10minutes", "pm10_60minutes", "pm10_6hours", "pm10_24hours",
    "pm1", "pm1_10minutes", "pm1_60minutes", "pm1_6hours", "pm1_24hours"
];
const TREND_LABELS = ["PM2.5", "PM10", "PM1"];
const TREND_EAQI = [0, 1, null]; // index into Eaqi.LIMITS; PM1 has no EAQI band (grey)
const TREND_BARS = 5;

// Last trend response, so cycling round the pages does not refetch: [objectid, fetched at, row]
var trendCache as Array? = null;

// One page per particle size; UP/DOWN move between them and past either end back to the main view.
// One query (about 3.4 KB) serves all three pages.
class TrendView extends WatchUi.View {

    private var _id;
    private var _name as String;
    private var _page as Number;
    private var _row as Array? = null;
    private var _code as Number? = null; // null = request in flight
    private var _fetcher as AirData.Fetcher?;

    function initialize(id, name as String, page as Number) {
        View.initialize();
        _id = id;
        _name = name;
        _page = page;
        if (trendCache != null && trendCache[0] == id && Time.now().value() - trendCache[1] < 120) {
            _row = trendCache[2];
            _code = 200;
        } else {
            _fetcher = new AirData.Fetcher(method(:onFetched));
            _fetcher.start("OBJECTID=" + id, TREND_FIELDS, TREND_FIELDS);
        }
    }

    function onFetched(code as Number, rows as Array<Array>?) as Void {
        _code = code;
        if (rows != null && rows.size() > 0) {
            _row = rows[0];
            trendCache = [_id, Time.now().value(), _row];
        }
        WatchUi.requestUpdate();
    }

    // Move by +1/-1; false when that leaves the trend pages (caller goes back to the main view)
    function turn(step as Number) as Boolean {
        var page = _page + step;
        if (page < 0 || page >= TREND_LABELS.size()) {
            return false;
        }
        _page = page;
        WatchUi.requestUpdate();
        return true;
    }

    function onUpdate(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w / 2;
        var j = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();

        dc.drawText(cx, h * 13 / 100, Graphics.FONT_SMALL, TREND_LABELS[_page], j);
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, h * 23 / 100, Graphics.FONT_XTINY, Ui.fit(dc, _name, Graphics.FONT_XTINY, w * 70 / 100), j);

        if (_row == null) {
            dc.drawText(cx, h / 2, Graphics.FONT_TINY, statusText(), j);
            return;
        }

        var values = _row.slice(4 + _page * TREND_BARS, 4 + (_page + 1) * TREND_BARS);
        // Scale: the largest value, but at least the top of "Good", so small values do not fill the chart
        var eaqi = TREND_EAQI[_page];
        var maxV = eaqi == null ? 5.0 : (Eaqi.LIMITS[eaqi] as Array<Number>)[0].toFloat();
        for (var i = 0; i < values.size(); i++) {
            if (isNum(values[i]) && values[i] > maxV) {
                maxV = values[i].toFloat();
            }
        }

        var labels = [
            WatchUi.loadResource(Rez.Strings.Now) as String,
            Lang.format(WatchUi.loadResource(Rez.Strings.AgeMin) as String, [10]),
            Lang.format(WatchUi.loadResource(Rez.Strings.AgeHour) as String, [1]),
            Lang.format(WatchUi.loadResource(Rez.Strings.AgeHour) as String, [6]),
            Lang.format(WatchUi.loadResource(Rez.Strings.AgeHour) as String, [24])
        ];
        var left = w * 14 / 100;
        var slot = (w - 2 * left) / values.size();
        var barW = slot * 6 / 10;
        var bottom = h * 74 / 100;
        var top = h * 38 / 100;
        for (var i = 0; i < values.size(); i++) {
            var x = left + i * slot + slot / 2;
            var v = values[i];
            var barH = 0;
            if (isNum(v)) {
                barH = (v.toFloat() / maxV * (bottom - top)).toNumber();
                var color = eaqi == null ? Graphics.COLOR_LT_GRAY : Ui.bandColor(Eaqi.level(eaqi, v));
                dc.setColor(color, color);
                dc.fillRectangle(x - barW / 2, bottom - barH, barW, barH > 0 ? barH : 1);
            }
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x, bottom - barH - 10, Graphics.FONT_XTINY, format(v), j);
            dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x, h * 81 / 100, Graphics.FONT_XTINY, labels[i], j);
        }
        dc.drawLine(left, bottom, w - left, bottom);
    }

    static function isNum(v) as Boolean {
        return v instanceof Number || v instanceof Float || v instanceof Double || v instanceof Long;
    }

    // One decimal below 10 so low readings stay distinguishable
    static function format(v) as String {
        return isNum(v) ? v.format(v < 10 ? "%.1f" : "%.0f") : "--";
    }

    private function statusText() as String {
        // 200 without a row: the station was not found
        return (_code == 200) ? WatchUi.loadResource(Rez.Strings.NoData) as String : requestStatus(_code);
    }
}

// UP/DOWN: previous/next particle page, or back to the main view past either end (as does BACK)
class TrendDelegate extends WatchUi.BehaviorDelegate {

    private var _view as TrendView;

    function initialize(view as TrendView) {
        BehaviorDelegate.initialize();
        _view = view;
    }

    function onNextPage() as Boolean {
        if (!_view.turn(1)) {
            WatchUi.popView(WatchUi.SLIDE_UP);
        }
        return true;
    }

    function onPreviousPage() as Boolean {
        if (!_view.turn(-1)) {
            WatchUi.popView(WatchUi.SLIDE_DOWN);
        }
        return true;
    }
}
