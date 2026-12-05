import Toybox.Application;
import Toybox.Communications;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Position;
import Toybox.WatchUi;

// Also used by the background refresh service (32 KB), so keep it lean.
(:background)
module AirData {

    const URL = "https://opencity.idvilnius.lt/atviras/rest/services/Aplinka/Oro_tarsa/MapServer/0/query";

    // Order defines the layout of each cached station row; keep in step with the enum below.
    // Every row layout (see TREND_COMMON) starts with name, latitude, longitude, last_seen.
    const FIELDS = [
        "name", "latitude", "longitude", "last_seen",
        "pm2_5_60minutes", "pm10_60minutes", "no2_ug_m3_60minutes", "o3_ug_m3_60minutes",
        "temperature", "humidity", "OBJECTID",
        "pm2_5", "pm10", "no2_ug_m3", "o3_ug_m3"
    ];
    // PM25..O3 are 1-hour averages (what the EAQI is defined on); *_NOW are the latest readings (shown)
    enum { NAME, LAT, LON, SEEN, PM25, PM10, NO2, O3, TEMP, HUM, ID, PM25_NOW, PM10_NOW, NO2_NOW, O3_NOW }

    // Subset the background refresh asks for: enough for summary() and parse()'s checks.
    // (f=geojson would drop ArcGIS's ~1 KB field metadata, but it is served as
    // application/geo+json, which Connect IQ may reject as a JSON response.)
    const SUMMARY_FIELDS = [
        "name", "latitude", "longitude", "last_seen",
        "pm2_5_60minutes", "pm10_60minutes", "no2_ug_m3_60minutes", "o3_ug_m3_60minutes", "OBJECTID",
        "pm2_5", "pm10", "no2_ug_m3"
    ];

    // Choices for the "Main value" setting (latest readings)
    const HEADLINE_KEYS = [PM25_NOW, PM10_NOW, NO2_NOW];
    const HEADLINE_LABELS = ["PM2.5", "PM10", "NO2"];

    const KEY_STATIONS = "stations";
    const KEY_SELECTED = "selected"; // favourite station name

    // ArcGIS response -> array of station rows, or null if the body is not a feature set
    // (ArcGIS reports query errors as HTTP 200 with {"error": ...}).
    // Rows follow `layout`; fields the query did not ask for stay null.
    function parse(data, layout as Array<String>) as Array<Array>? {
        if (!(data instanceof Dictionary) || !(data["features"] instanceof Array)) {
            return null;
        }
        var out = [] as Array<Array>;
        var features = data["features"] as Array;
        for (var i = 0; i < features.size(); i++) {
            var f = features[i];
            var a = (f instanceof Dictionary) ? f["attributes"] : null;
            if (!(a instanceof Dictionary) || !(a["name"] instanceof String)
                    || a["latitude"] == null || a["longitude"] == null) {
                continue; // unusable without a name and position
            }
            var row = new [layout.size()];
            for (var k = 0; k < layout.size(); k++) {
                row[k] = a[layout[k]];
            }
            // epoch ms does not fit a 32-bit Number; keep seconds
            row[SEEN] = (row[SEEN] == null) ? null : (row[SEEN] / 1000).toNumber();
            out.add(row);
        }
        return out;
    }

    function getStations() as Array<Array>? {
        var s = Storage.getValue(KEY_STATIONS) as Array<Array>?;
        // cache written by an older version with a different row layout: ignore until refetched
        return (s == null || (s.size() > 0 && s[0].size() != FIELDS.size())) ? null : s;
    }

    function currentStation() as Array? {
        var stations = getStations();
        if (stations == null) {
            return null;
        }
        return choose(stations, Storage.getValue(KEY_SELECTED), Settings.get(Settings.AUTO),
            position(), Settings.get(Settings.SKIP_OFFLINE), Settings.get(Settings.MAX_KM));
    }

    // Station-choice rules, kept free of storage and GPS so they can be tested:
    // fixed mode -> favourite; auto -> nearest (fresh ones if skipOffline), but the favourite
    // when the nearest is beyond maxKm (0 = no limit) or there is no position.
    function choose(stations as Array<Array>, favName, auto as Boolean, pos as Array?,
            skipOffline as Boolean, maxKm as Number) as Array? {
        if (stations.size() == 0) {
            return null;
        }
        var fav = null;
        for (var i = 0; i < stations.size(); i++) {
            if (stations[i][NAME].equals(favName)) {
                fav = stations[i];
            }
        }
        if (fav != null && (!auto || pos == null)) {
            return fav;
        }
        if (pos == null) {
            return stations[0];
        }
        var candidates = stations;
        if (skipOffline) {
            candidates = [] as Array<Array>;
            for (var i = 0; i < stations.size(); i++) {
                if (!Ui.isStale(stations[i][SEEN])) {
                    candidates.add(stations[i]);
                }
            }
            if (candidates.size() == 0) {
                candidates = stations; // everything offline: better an old reading than none
            }
        }
        var nearest = byDistance(candidates, pos)[0];
        if (fav != null && maxKm > 0 && distance(pos, nearest) > maxKm) {
            return fav;
        }
        return nearest;
    }

    // Last known watch position as [lat, lon] in degrees, or null without a fix
    function position() as Array? {
        var info = Position.getInfo();
        if (info == null || info.position == null || info.accuracy == Position.QUALITY_NOT_AVAILABLE) {
            return null;
        }
        return info.position.toDegrees();
    }

    // Kilometres; equirectangular approximation, accurate enough at city scale
    function distance(pos as Array, row as Array) as Float {
        var dy = row[LAT] - pos[0];
        var dx = (row[LON] - pos[1]) * Math.cos(Math.toRadians(pos[0]));
        return (Math.sqrt(dx * dx + dy * dy) * 111.32).toFloat();
    }

    // "1.2 km", with the decimal separator of the watch language
    function distanceText(pos as Array, row as Array) as String {
        var t = distance(pos, row).format("%.1f");
        var dot = t.find(".");
        if (dot != null) {
            t = t.substring(0, dot) + WatchUi.loadResource(Rez.Strings.DecimalSep) + t.substring(dot + 1, t.length());
        }
        return t + " km";
    }

    // Stations nearest first. Insertion sort: Array.sort is not available on the Fenix 6 (API 3.4).
    function byDistance(stations as Array<Array>, pos as Array) as Array<Array> {
        var out = [] as Array<Array>;
        var dist = [] as Array<Float>;
        for (var i = 0; i < stations.size(); i++) {
            var d = distance(pos, stations[i]);
            out.add(stations[i]);
            dist.add(d);
            var k = out.size() - 1;
            while (k > 0 && dist[k - 1] > d) {
                out[k] = out[k - 1];
                dist[k] = dist[k - 1];
                k--;
            }
            out[k] = stations[i];
            dist[k] = d;
        }
        return out;
    }

    // [label, value] of the "Main value" setting; PM2.5 when the station does not measure it
    function headline(row as Array) as Array {
        var i = Settings.get(Settings.HEADLINE) as Number;
        if (row[HEADLINE_KEYS[i]] == null) {
            i = 0;
        }
        return [HEADLINE_LABELS[i], row[HEADLINE_KEYS[i]]];
    }

    // What the glance shows: [name, band, label, value, seen, objectid]
    function summary(row as Array) as Array {
        var h = headline(row);
        return [row[NAME], Eaqi.band(row), h[0], h[1], row[SEEN], row[ID]];
    }

    // Recompute the glance after data, position or settings change
    function refreshGlance() as Void {
        var row = currentStation();
        if (row == null) {
            return;
        }
        try {
            Storage.setValue(Ui.KEY_GLANCE, summary(row));
        } catch (e) {
            // object store full: the glance keeps its previous summary
        }
    }

    // Queries stations matching an ArcGIS where-clause, asking only for the given fields:
    // all stations with FIELDS is about 12 KB; one station with SUMMARY_FIELDS about 1.3 KB,
    // which is what the 32 KB background can afford.
    // Calls back with the response code and the rows parsed into `layout` (null unless code is 200).
    class Fetcher {
        private var _done as Method(code as Number, rows as Array<Array>?) as Void;
        private var _layout as Array<String> = FIELDS;
        private var _params as Dictionary?;
        private var _retried = false;

        function initialize(done as Method(code as Number, rows as Array<Array>?) as Void) {
            _done = done;
        }

        function start(where as String, fields as Array<String>, layout as Array<String>) as Void {
            _layout = layout;
            var out = "";
            for (var i = 0; i < fields.size(); i++) {
                out += (i == 0 ? "" : ",") + fields[i];
            }
            _params = { "where" => where, "outFields" => out, "returnGeometry" => "false", "f" => "json" };
            send();
        }

        private function send() as Void {
            Communications.makeWebRequest(URL, _params,
                { :method => Communications.HTTP_REQUEST_METHOD_GET,
                  :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON },
                method(:onReceive));
        }

        function onReceive(code as Number, data as Dictionary or String or Null) as Void {
            // Timeouts (-300) happen on real watches when the phone link is slow or busy: retry once
            if (code == Communications.NETWORK_REQUEST_TIMED_OUT && !_retried) {
                _retried = true;
                send();
                return;
            }
            var rows = null;
            if (code == 200) {
                rows = parse(data, _layout);
                if (rows == null) {
                    code = Communications.INVALID_HTTP_BODY_IN_NETWORK_RESPONSE;
                }
            }
            _done.invoke(code, rows);
        }
    }
}
