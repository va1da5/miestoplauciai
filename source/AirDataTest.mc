import Toybox.Communications;
import Toybox.Lang;
import Toybox.Test;
import Toybox.Time;
import Toybox.WatchUi;

(:test)
function parseKeepsValidStationsOnly(logger as Logger) as Boolean {
    var rows = AirData.parse({ "features" => [
        { "attributes" => { "name" => "A", "latitude" => 54.7d, "longitude" => 25.2d,
                            "last_seen" => 1796463120000l, "pm2_5_60minutes" => 3.5 } },
        { "attributes" => { "name" => "no position", "latitude" => null, "longitude" => 25.2d } },
        { "geometry" => {} }
    ] }, AirData.FIELDS);
    Test.assertEqual(rows.size(), 1);
    var r = rows[0];
    Test.assertEqual(r.size(), AirData.O3_NOW + 1); // FIELDS and enum in step
    Test.assertEqual(r[AirData.NAME], "A");
    Test.assertEqual(r[AirData.SEEN], 1796463120);
    Test.assertEqual(r[AirData.PM25], 3.5);
    Test.assert(r[AirData.NO2] == null);
    return true;
}

(:test)
function parseRejectsArcgisError(logger as Logger) as Boolean {
    Test.assert(AirData.parse({ "error" => { "code" => 400 } }, AirData.FIELDS) == null);
    Test.assert(AirData.parse("not json", AirData.FIELDS) == null);
    return true;
}

(:test)
function byDistanceSortsNearestFirst(logger as Logger) as Boolean {
    var center = [54.6872d, 25.2797d]; // Vilnius old town
    var far = ["Zujunai", 54.72728, 25.169634];
    var near = ["Kudirkos", 54.687351, 25.279945];
    var mid = ["Antakalnis", 54.701992, 25.310047];
    var rows = AirData.byDistance([far, near, mid], center);
    Test.assertEqual(rows[0][AirData.NAME], "Kudirkos");
    Test.assertEqual(rows[1][AirData.NAME], "Antakalnis");
    Test.assertEqual(rows[2][AirData.NAME], "Zujunai");
    var d = AirData.distance(center, far); // about 8 km
    Test.assert(d > 7.0 && d < 9.0);
    return true;
}

(:test)
function distanceTextUsesLanguageSeparator(logger as Logger) as Boolean {
    var t = AirData.distanceText([54.6872d, 25.2797d], ["X", 54.6962d, 25.2797d]); // 1.0 km north
    var sep = WatchUi.loadResource(Rez.Strings.DecimalSep) as String;
    Test.assertEqual(t, "1" + sep + "0 km");
    return true;
}

function testRow(name as String, lat as Double, lon as Double, seen as Number) as Array {
    var r = new [AirData.FIELDS.size()];
    r[AirData.NAME] = name;
    r[AirData.LAT] = lat;
    r[AirData.LON] = lon;
    r[AirData.SEEN] = seen;
    return r;
}

(:test)
function chooseFollowsSettings(logger as Logger) as Boolean {
    var now = Time.now().value();
    var center = [54.6872d, 25.2797d];
    var near = testRow("near", 54.6873d, 25.2799d, now - 7200); // ~0 km, offline (2 h old)
    var mid = testRow("mid", 54.7020d, 25.3100d, now);          // ~2.5 km
    var fav = testRow("fav", 54.7273d, 25.1696d, now);          // ~8 km
    var all = [near, mid, fav];

    // fixed mode: favourite regardless of position
    Test.assertEqual(AirData.choose(all, "fav", false, center, false, 0)[AirData.NAME], "fav");
    // auto: nearest
    Test.assertEqual(AirData.choose(all, "fav", true, center, false, 0)[AirData.NAME], "near");
    // auto + skip offline: nearest fresh one
    Test.assertEqual(AirData.choose(all, "fav", true, center, true, 0)[AirData.NAME], "mid");
    // auto + max 1 km: nearest fresh is 2.5 km away -> favourite
    Test.assertEqual(AirData.choose(all, "fav", true, center, true, 1)[AirData.NAME], "fav");
    // auto + max 3 km: within limit
    Test.assertEqual(AirData.choose(all, "fav", true, center, true, 3)[AirData.NAME], "mid");
    // no position: favourite, else first station
    Test.assertEqual(AirData.choose(all, "fav", true, null, true, 0)[AirData.NAME], "fav");
    Test.assertEqual(AirData.choose(all, null, true, null, true, 0)[AirData.NAME], "near");
    // max distance without a favourite: still the nearest
    Test.assertEqual(AirData.choose(all, null, true, center, true, 1)[AirData.NAME], "mid");
    Test.assert(AirData.choose([], null, true, center, true, 0) == null);
    return true;
}

(:test)
function summaryUsesHeadlineWithFallback(logger as Logger) as Boolean {
    var r = testRow("A", 54.7d, 25.2d, 100);
    r[AirData.PM25_NOW] = 12.0;
    r[AirData.PM10_NOW] = 20.0;
    r[AirData.ID] = 439;
    var saved = Settings.get(Settings.HEADLINE);

    Settings.set(Settings.HEADLINE, 1); // PM10
    var s = AirData.summary(r);
    Test.assertEqual(s[2], "PM10");
    Test.assertEqual(s[3], 20.0);
    Test.assertEqual(s[5], 439);

    Settings.set(Settings.HEADLINE, 2); // NO2, which this station lacks
    Test.assertEqual(AirData.summary(r)[2], "PM2.5");

    Settings.set(Settings.HEADLINE, saved);
    return true;
}

(:test)
function summaryFieldsAreEnoughForSummary(logger as Logger) as Boolean {
    // A background response carries only SUMMARY_FIELDS; parse must accept it and summary must work.
    var attrs = {};
    for (var i = 0; i < AirData.SUMMARY_FIELDS.size(); i++) {
        attrs[AirData.SUMMARY_FIELDS[i]] = 1.0;
    }
    attrs["name"] = "A";
    attrs["last_seen"] = 1796463120000l;
    attrs["OBJECTID"] = 439;
    var rows = AirData.parse({ "features" => [{ "attributes" => attrs }] }, AirData.FIELDS);
    Test.assertEqual(rows.size(), 1);
    var s = AirData.summary(rows[0]);
    Test.assertEqual(s[0], "A");
    Test.assertEqual(s[5], 439);
    Test.assert(rows[0][AirData.TEMP] == null); // not requested
    return true;
}

class FetchRecorder {
    var calls = 0;
    var lastCode = 0;
    function initialize() {}
    function done(code as Number, rows as Array<Array>?) as Void {
        calls++;
        lastCode = code;
    }
}

(:test)
function fetcherRetriesTimeoutOnce(logger as Logger) as Boolean {
    var rec = new FetchRecorder();
    var f = new AirData.Fetcher(rec.method(:done));
    f.start("OBJECTID=-1", AirData.SUMMARY_FIELDS, AirData.FIELDS); // sets up the request to resend
    f.onReceive(Communications.NETWORK_REQUEST_TIMED_OUT, null); // first timeout: retried, not reported
    Test.assertEqual(rec.calls, 0);
    f.onReceive(Communications.NETWORK_REQUEST_TIMED_OUT, null); // second: reported
    Test.assertEqual(rec.calls, 1);
    Test.assertEqual(rec.lastCode, Communications.NETWORK_REQUEST_TIMED_OUT);
    return true;
}
