import Toybox.Lang;

// European Air Quality Index, EEA bands revised 2024 (ETC HE Report 2024/17): hourly µg/m³ for all pollutants.
// (:background) because AirData.summary() runs in the background refresh.
(:background)
module Eaqi {

    enum { GOOD, FAIR, MODERATE, POOR, VERY_POOR, EXTREMELY_POOR }

    const POLLUTANTS = [AirData.PM25, AirData.PM10, AirData.NO2, AirData.O3];
    // Upper limit (inclusive) of Good .. Very poor for each entry of POLLUTANTS; above the last is Extremely poor.
    const LIMITS = [
        [5, 15, 50, 90, 140],
        [15, 45, 120, 195, 270],
        [10, 25, 60, 100, 150],
        [60, 100, 120, 160, 180]
    ];

    // Band of one value of POLLUTANTS[i]; null if the value is missing or malformed
    function level(i as Number, v) as Number? {
        if (!(v instanceof Number || v instanceof Float || v instanceof Double || v instanceof Long)) {
            return null;
        }
        var limits = LIMITS[i] as Array<Number>;
        var b = 0;
        while (b < limits.size() && v > limits[b]) {
            b++;
        }
        return b;
    }

    // Worst band over the pollutants the station reports; null if it reports none of them.
    function band(row as Array) as Number? {
        var worst = null;
        for (var i = 0; i < POLLUTANTS.size(); i++) {
            var b = level(i, row[POLLUTANTS[i]]);
            if (b != null && (worst == null || b > worst)) {
                worst = b;
            }
        }
        return worst;
    }
}
