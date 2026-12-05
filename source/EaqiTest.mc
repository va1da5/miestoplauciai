import Toybox.Lang;
import Toybox.Test;

(:test)
function eaqiBands(logger as Logger) as Boolean {
    var r = new [AirData.FIELDS.size()];
    Test.assert(Eaqi.band(r) == null); // no pollutants reported

    r[AirData.PM25] = 5.0;   Test.assertEqual(Eaqi.band(r), Eaqi.GOOD);   // limit is inclusive
    r[AirData.PM25] = 5.1;   Test.assertEqual(Eaqi.band(r), Eaqi.FAIR);
    r[AirData.PM25] = 140.1; Test.assertEqual(Eaqi.band(r), Eaqi.EXTREMELY_POOR);

    r[AirData.PM25] = 3.2d;  // Double, as the JSON parser may return
    r[AirData.NO2] = 70;     // NO2 is worse and wins
    Test.assertEqual(Eaqi.band(r), Eaqi.POOR);

    r[AirData.NO2] = null;
    r[AirData.O3] = "bad";   // malformed value is ignored
    Test.assertEqual(Eaqi.band(r), Eaqi.GOOD);
    Test.assertEqual(Eaqi.level(1, 46), Eaqi.MODERATE); // single value, PM10
    Test.assert(Eaqi.level(1, null) == null);
    return true;
}
