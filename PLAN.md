# Miesto Plaučiai: original plan and decision log

> Historical notes from the planning phase. Some sections (for example "Screens") describe the first design; **README.md describes the current app.**

## Decisions
- **Form:** Connect IQ widget with a glance, for the fenix 6 family (6, 6S, 6 Pro, 6S Pro, 6X Pro) and the fenix 7. On the fenix 7 (CIQ 5) a widget runs as a glance plus a full-screen app.
- **Station:** nearest by GPS, with a list of nearby stations to switch to (choice saved).
- **Headline:** EU EAQI band (6 levels) computed on the watch from 1 h averages of PM2.5, PM10, NO2 and O3, using whichever the station has. The worst pollutant sets the colour.
- **Language:** Lithuanian and English, following the watch's language setting. Station names come from the API.
- **No backend:** the watch calls the city API directly through the phone, with a trimmed query.

## API call
`GET .../Oro_tarsa/MapServer/0/query?where=1=1&outFields=<11 fields>&returnGeometry=false&f=json`
- Fetches all 38 stations in about 15 KB (1 h averages for the EAQI colour plus latest readings for display) and sorts them by distance on the watch, so outside Vilnius needs no special handling. The field list is `AirData.FIELDS`.
- Query errors come back as HTTP 200 with `{"error":…}`, so parse() only accepts responses that contain `features`.
- Fields vary by vendor: treat every value as optional and show only the ones that are present.
- `last_seen` is stored in epoch **seconds**. Show the reading's age, and dim readings older than 1 h.

## Screens
1. **Glance:** colour bar, PM2.5, station name, age.
2. **Main:** EAQI verdict in colour, the pollutants the station has, temperature and humidity, age. Select opens the list.
3. **Station list:** nearest 5 by distance. Select saves the choice and goes back to Main.
4. **Trend:** PM2.5 1 h / 6 h / 24 h / 1 week as bars (optional, last).

## Build steps
1. ✅ Install the Connect IQ SDK and the Fenix 6 device files. Create the widget project skeleton, then get Hello World running in the simulator.
2. ✅ Fetch and parse the data. Cache it in `Application.Storage`. Handle errors: no phone, HTTP error, empty result.
3. ✅ EAQI calculation (`source/Eaqi.mc`): revised 2024 EEA hourly bands (ETC HE 2024/17). Checked against Open-Meteo's table because the EEA site was down. Confirm against airindex.eea.europa.eu.
4. ✅ Main view and glance, with colour bands and age.
5. ✅ GPS position (last known at first, then a new fix on every open and return from the menus) → nearest station → station list (all stations, nearest first, with "Nearest (auto)" at the top).
6. ✅ Lithuanian/English strings, including the decimal separator.
7. ✅ Side-loaded to a fenix 7 (`bin/release/MiestoPlauciai-fenix7.prg` → `GARMIN/Apps`). Release builds: `monkeyc -r`. Tests pass on fenix7 and fenix6pro.
8. ✅ Trend view: UP/DOWN cycle Main → PM2.5 → PM10 → PM1 → Main. Each page has 5 bars: now, 10 min, 1 h, 6 h, 24 h. One query (about 3.4 KB) serves all three pages and is reused for 2 min. START in the main view opens Settings, whose first item also opens the trends (for a fenix 6 with glances off, where UP/DOWN belong to the widget loop).

## Settings and glance refresh (added after step 6)
- **Settings menu:** START or MENU (hold UP) in the main view opens it. UP/DOWN cycle through the trend pages.
  - **Station:** "Nearest (auto)" or a fixed station. Picking a station makes it the favourite. Auto mode keeps the favourite as the fallback.
  - **Skip offline stations** (default on): auto mode ignores readings older than 1 h.
  - **Nearest within:** off / 1 / 3 / 5 km. Beyond that limit, the favourite is used.
  - **Main value:** PM2.5 / PM10 / NO2. Falls back to PM2.5 if the station doesn't measure it. The EAQI colour is unchanged.
  - **Glance refresh:** off / 15 / 30 (default) / 60 min.
- **Background refresh:** fetches only the glance's station (`OBJECTID=n` with only `AirData.SUMMARY_FIELDS`, about 1.4 KB; JSON is used rather than GeoJSON because of its content type) to fit the 32 KB background limit. It refreshes the station chosen when the widget was last opened; nearest-by-GPS is only recomputed when the widget is open.
- Settings live in `Application.Storage` (`source/Settings.mc`), not in the Garmin Connect phone app.

## Out of scope for v1
Alerts, a watch-face complication or data field, a map, phone-app settings, particle counts and pressure.

## Open questions
- Vendor 2 stations report temperatures around 0–1 °C while the others report 5–12 °C. Find out whether this is real or a units issue.
- Keep `data/` (proxy CA key and capture) out of git and out of the app.
