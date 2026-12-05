# Miesto Plaučiai: Garmin air-quality widget

> **Disclaimer**: This was mostly made with Claude Code.

A Connect IQ widget for Garmin fēnix watches that shows Vilnius air pollution from the city's open sensor network (Miesto Plaučiai, "City Lungs"). It shows the nearest station's air quality as an EU EAQI colour, the latest particle readings, particle trends and a glance that refreshes in the background.

- **Targets:** fēnix 6 family (6, 6S, 6 Pro, 6S Pro, 6X Pro; Connect IQ 3.4) and fēnix 7 (Connect IQ 5.x). Tested on a real fēnix 7.
- **Language:** English and Lithuanian, following the watch's language setting.
- **No backend:** the watch calls the city's public ArcGIS API through the Garmin Connect phone app.

`PLAN.md` holds the original planning notes and decision history. This README describes the current state.

<img width="200px" src="./imgs/1.png"> <img width="200px" src="./imgs/2.png"> <img width="200px" src="./imgs/3.png"> <img width="200px" src="./imgs/4.png">

---

## Using it

| Screen          | UP / DOWN                                      | START           | MENU (hold UP) | BACK      |
| --------------- | ---------------------------------------------- | --------------- | -------------- | --------- |
| **Glance**      | scroll the glances                             | open the widget |                |           |
| **Main view**   | trend pages                                    | Settings        | Settings       | exit      |
| **Trend pages** | Main → PM2.5 → PM10 → PM1 → Main (UP reverses) |                 |                | main view |
| **Menus**       | move                                           | select          |                | back      |

- **Main view:** an EAQI colour header with the level name, the station and its distance, the main value as a large number, the other pollutants the station measures, temperature, humidity and the reading's age. Readings older than 1 h are drawn grey.
- **Trend pages:** 5 bars per particle size: **now, 10 min, 1 h, 6 h, 24 h**. PM2.5 and PM10 bars use EAQI colours. PM1 has no EAQI band, so its bars are grey.
- **Glance:** a colour bar, the level, the main value, the station and the reading's age. It reads cached values only. Before the first fetch it says "Press START".
- **Settings:**

  | Item                  | Choices                          | Behaviour                                                                                                                           |
  | --------------------- | -------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------- |
  | Particle trends       |                                  | opens the PM2.5 trend page (on a fēnix 6 with glances off, this is the only route; see Gotchas)                                     |
  | Station               | Nearest (auto) / any station     | Picking a station makes it the **favourite** and fixes it. "Nearest" switches back to auto and keeps the favourite as the fallback. |
  | Skip offline stations | on (default) / off               | auto mode ignores readings older than 1 h (uses them anyway if all are offline)                                                     |
  | Nearest within        | Off / 1 / 3 / 5 km               | beyond this distance, the favourite is used                                                                                         |
  | Main value            | PM2.5 / PM10 / NO2               | big number and glance; falls back to PM2.5 if the station doesn't measure it                                                        |
  | Glance refresh        | Off / 15 / 30 (default) / 60 min | background refresh interval                                                                                                         |

## Data source

- **Endpoint:** `GET https://opencity.idvilnius.lt/atviras/rest/services/Aplinka/Oro_tarsa/MapServer/0/query`. It's public, with no authentication, and the browser headers in `data.rest` aren't needed.
- **Layer field list:** `…/MapServer/0?f=json`. `air-quality-data.json` is a full sample response; `data.rest` has example requests.
- **About 38 stations from 4 vendors** (`Tiekejas`). Fields vary by vendor: all have PM1/PM2.5/PM10 and humidity, about 15 have NO₂, 5 have CO/O₃, 2 have SO₂ and 1 has VOC. **Treat every value as optional.**
- **The API's `aqi` field is always null.** The watch computes the EAQI itself.
- **Rolling averages** exist per pollutant as `<base>_10minutes|30minutes|60minutes|6hours|24hours|1week` (bases include `pm2_5`, `pm10`, `pm1`, `no2_ug_m3`, `o3_ug_m3`, `co_mg_m3`, `co2_ppm`, `so2_ug_m3`, `no_ug_m3`, `nh3_ug_m3` and `voc`). There are also singular `pm2_5_10minute`… duplicates; ignore them.
- **`last_seen`** is in epoch **milliseconds**, which overflows a 32-bit Number, so the watch stores seconds.
- **API quirks:**
  - Query errors come back as **HTTP 200** with `{"error":…}`, so `parse()` only accepts bodies that contain `features`.
  - A query asking for **too many fields** fails (55 at once fails; 19 works).
  - `f=json` adds about 1 KB of `fields`/`fieldAliases` metadata to every response. `f=geojson` drops it, but it's served as `application/geo+json`, which Connect IQ may reject, so the code uses JSON.
  - No ordering is applied; the watch sorts by distance itself.

### Queries the app makes

| When               | `where`              | Fields                                                                                                                            | Size                      |
| ------------------ | -------------------- | --------------------------------------------------------------------------------------------------------------------------------- | ------------------------- |
| Widget opens       | `1=1` (all stations) | `AirData.FIELDS`: name, position, `last_seen`, 1 h PM2.5/PM10/NO₂/O₃, temperature, humidity, `OBJECTID`, latest PM2.5/PM10/NO₂/O₃ | ~14.8 KB                  |
| Background refresh | `OBJECTID=n`         | `AirData.SUMMARY_FIELDS`                                                                                                          | ~1.9 KB                   |
| First trend page   | `OBJECTID=n`         | `TREND_FIELDS`: latest plus 10 min/1 h/6 h/24 h for PM2.5, PM10, PM1                                                              | ~3.2 KB, reused for 2 min |

A timeout (-300) is retried once automatically; real watches hit it now and then.

### EAQI

`source/Eaqi.mc` implements the **revised 2024 EEA bands** (ETC HE Report 2024/17), which use **hourly** values for all pollutants. The upper limits are inclusive:

| µg/m³ (1 h) | Good | Fair | Moderate | Poor | Very poor | Extremely poor |
| ----------- | ---- | ---- | -------- | ---- | --------- | -------------- |
| PM2.5       | ≤5   | ≤15  | ≤50      | ≤90  | ≤140      | >140           |
| PM10        | ≤15  | ≤45  | ≤120     | ≤195 | ≤270      | >270           |
| NO₂         | ≤10  | ≤25  | ≤60      | ≤100 | ≤150      | >150           |
| O₃          | ≤60  | ≤100 | ≤120     | ≤160 | ≤180      | >180           |

- The colour comes from the **1-hour averages**. The worst pollutant wins.
- The numbers on screen are the **latest readings**, so a short spike can show a high number under a calm colour. This is deliberate, because the EEA defines the index on hourly values.
- The table was cross-checked against Open-Meteo's published table while the EEA site was down. Re-check it against airindex.eea.europa.eu.
- The band colours are snapped to the fēnix's 64-colour MIP palette (channels 00/55/AA/FF) in `Ui.BAND_COLORS`.

## Code layout

| File                                         | What                                                                                                                                                                                                  |
| -------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `source/MiestoPlauciaiApp.mc`                | App entry: main view, glance, background service, `onBackgroundData` (stores the new glance summary)                                                                                                  |
| `source/AirData.mc`                          | **(:background)** Field lists, row layout enum, `parse()`, `Fetcher` (request plus one retry on timeout), station choice (`choose()`, pure and tested), distance and sort, `summary()` for the glance |
| `source/Eaqi.mc`                             | **(:background)** EAQI bands: `level(i, v)` and `band(row)`                                                                                                                                           |
| `source/Settings.mc`                         | **(:background)** Settings in `Application.Storage`, with defaults, choice lists and background scheduling                                                                                            |
| `source/RefreshService.mc`                   | **(:background)** Temporal event: re-fetches the glance's station by `OBJECTID`                                                                                                                       |
| `source/Ui.mc`                               | **(:glance :background)** Colours, level names, age text, number formatting, text truncation                                                                                                          |
| `source/AirGlanceView.mc`                    | **(:glance)** Glance; reads only `Ui.KEY_GLANCE`                                                                                                                                                      |
| `source/MainView.mc`                         | Main view, `MainDelegate`, shared `requestStatus()`, `openTrends()`                                                                                                                                   |
| `source/TrendView.mc`                        | Trend pages and their delegate; `trendCache`                                                                                                                                                          |
| `source/SettingsMenu.mc`                     | Settings `Menu2` and the generic one-of-N `ChoiceDelegate`                                                                                                                                            |
| `source/StationMenu.mc`                      | Station list: "Nearest (auto)", then all stations nearest first, with distance and level                                                                                                              |
| `source/*Test.mc`                            | Unit tests (`(:test)`): parsing, station choice, distance, decimal separator, EAQI, summary/main value, timeout retry, and headless rendering of the main view, menus and trend pages                 |
| `resources/strings`, `resources-lit/strings` | English / Lithuanian text; **keep the ids identical** in both                                                                                                                                         |
| `resources/drawables/launcher_icon.svg`      | 40×40 icon (lungs with a skyline), palette colours only                                                                                                                                               |

**Storage keys** (`Application.Storage`):

| Key                                                      | Contents                                                                                                                               |
| -------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------- |
| `stations`                                               | Array of rows in `AirData.FIELDS` layout. A cache with a different row length (from an older version) is ignored until the next fetch. |
| `selected`                                               | Favourite station name                                                                                                                 |
| `glance`                                                 | `[name, band, label, value, seen, objectid]`, written by the main view and the background refresh                                      |
| `auto`, `skipOffline`, `maxKm`, `headline`, `refreshMin` | Settings                                                                                                                               |

**Memory limits:**

|                      | fēnix 6 | fēnix 7                               |
| -------------------- | ------- | ------------------------------------- |
| Glance               | 32 KB   | 64 KB                                 |
| Background           | 32 KB   | 64 KB                                 |
| Widget (full screen) | 64 KB   | app limit (CIQ 5 widgets run as apps) |

The fēnix 6 widget limit is the tightest: the ~14.8 KB all-stations response is parsed into a dictionary several times that size, so check the simulator's memory view (File → View Memory) before adding fields. The glance never parses network data; the background only fetches one station.

## Development setup (Fedora)

1. **SDK:** install the Connect IQ SDK Manager, then download the SDK (currently 9.3.0) and the fēnix 6/7 device files. The current SDK path is in `~/.Garmin/ConnectIQ/current-sdk.cfg`.
2. **Developer key:** `~/.Garmin/ConnectIQ/developer_key.der` (4096-bit RSA, PKCS#8 DER). **Back it up.** Publishing updates to the Connect IQ Store needs the same key. To make a new one:
   ```sh
   openssl genrsa -out key.pem 4096
   openssl pkcs8 -topk8 -inform PEM -outform DER -in key.pem -out developer_key.der -nocrypt
   ```
3. **Simulator:** it needs `libwebkit2gtk-4.0`, which Fedora 44 (and Ubuntu 24.04) no longer ship, so it runs in an **Ubuntu 22.04 toolbox named `ciq`**:
   ```sh
   toolbox create --distro ubuntu --release 22.04 ciq
   toolbox run -c ciq sudo apt-get install -y libwebkit2gtk-4.0-37 libusb-1.0-0 libsm6
   ```
   `monkeyc` and `monkeydo` run on the host, because Java isn't in the toolbox.

## Build, run, test

```sh
SDK=$(cat ~/.Garmin/ConnectIQ/current-sdk.cfg); KEY=~/.Garmin/ConnectIQ/developer_key.der

./run.sh                      # build for fenix7, start the simulator if needed, load; prints the app console
./run.sh fenix6pro            # another device

# unit tests (needs the simulator running)
$SDK/bin/monkeyc -d fenix7 -f monkey.jungle -o bin/test.prg -y $KEY -w --unit-test
$SDK/bin/monkeydo bin/test.prg fenix7 -t

# strict type check: shows code the glance/background can't reach (many warnings are expected; see below)
$SDK/bin/monkeyc -d fenix7 -f monkey.jungle -o /tmp/l2.prg -y $KEY -w -l 2

# release package for side-loading
$SDK/bin/monkeyc -d fenix7 -f monkey.jungle -o bin/release/MiestoPlauciai-fenix7.prg -y $KEY -r -w
```

**Side-loading:** connect the watch over USB. The fēnix shows up as an **MTP** device, `mtp://091e_…`, mounted under `/run/user/$UID/gvfs/`. Check `GARMIN/GarminDevice.xml` to confirm the model, then copy the `.prg` into `GARMIN/Apps/` (that's the folder's case on the fēnix 7), for example with `gio copy`. Unplug, and the watch installs it and removes the `.prg`. Crash logs end up in `GARMIN/Apps/LOGS/CIQ_LOG.YML`.

**Simulator testing:**

- **Background refresh:** turn on Launch in Glance Mode, then use Simulation → Background Events → Temporal Event.
- **Position:** Simulation → Set Position. Vilnius old town is 54.6872, 25.2797.
- **Phone off:** Settings → Connection Type.

## Gotchas (learned the hard way)

- **Code the glance or background calls must be annotated** `(:glance)` / `(:background)`, or it crashes at runtime only. The default build **doesn't warn**; build with `-l 2` and look for "not available in all function scopes" in code that actually runs there. Warnings for functions the background never calls, such as `getInitialView`, are expected.
- **UP/DOWN on a widget's first screen belong to the watch's widget loop** when glances are off: in the simulator with glance mode off, and on a fēnix 6 with glances disabled. On a fēnix 7 they reach the app. That's why the trends are also reachable from Settings.
- **Simulator glance mode:** while it's on, START never opens the full widget in this simulator version, so turn it off to test the main view. The simulator's crash log is `/tmp/com.garmin.connectiq/GARMIN/APPS/LOGS/CIQ_LOG.YML`; "Signature check failed" there comes from the simulator, not the app.
- **`monkeydo` in a detached subshell `( … &)`** loads the app but drops the console, so app errors aren't shown. Run it in the foreground (as `run.sh` does).
- **`pkill -f bin/simulator`** also kills the calling shell. Use `pgrep -x simulator` and `kill <pid>`.
- **Class constants** can't be read as `ClassName.CONST` from outside the class. Use module- or file-level `const`.
- **Resource ids** are typed `ResourceId`, not `Symbol`. `Test.assertEqual(null, …)` throws; use `Test.assert(x == null)`.
- **`Array.sort`** isn't available on Connect IQ 3.4 (fēnix 6). `AirData.byDistance` uses an insertion sort.
- **Offscreen bitmaps in tests:** on Connect IQ 4+ (fēnix 7), use `Graphics.createBufferedBitmap(...).get()`; `new BufferedBitmap` is for 3.x. See `testDc()`.
- **Fonts:** stick to ASCII plus Lithuanian letters, "°", "·" and "…" in drawn text. Pollutant labels avoid subscripts ("NO2", not "NO₂").

## Ideas and open questions

- More fēnix 7 models (7S, 7X, Pro) and fēnix 8 only need product ids in `manifest.xml`, plus a test run.
- Show gas trends (NO₂, O₃, CO…) as extra trend pages. The fields exist, but stay within the server's per-query field limit.
- Smaller open-widget fetch: station list only (~5.8 KB) plus the shown station (~1.9 KB), at the cost of a second request and losing the level in the station list.
- Honour the watch's imperial units (°F, miles); currently always °C and km.
- Vendor 2 stations report temperatures around 0–1 °C while the others report 5–12 °C. Check whether this is real or a units problem.
- `data/` holds a proxy CA private key and a traffic capture from discovering the API. It's git-ignored; never ship or commit it.
