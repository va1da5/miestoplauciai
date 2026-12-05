import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

// "Nearest (auto)" first, then all stations nearest first with distance and EAQI band.
class StationMenu extends WatchUi.Menu2 {

    function initialize() {
        Menu2.initialize({ :title => WatchUi.loadResource(Rez.Strings.Stations) as String });
        var fav = Storage.getValue(AirData.KEY_SELECTED);
        var auto = Settings.get(Settings.AUTO);
        addItem(new WatchUi.MenuItem(WatchUi.loadResource(Rez.Strings.Nearest) as String,
            fav == null ? null : Lang.format(WatchUi.loadResource(Rez.Strings.FallbackFmt) as String, [fav]),
            :nearest, null));

        var stations = AirData.getStations();
        if (stations == null) {
            return;
        }
        var pos = AirData.position();
        if (pos != null) {
            stations = AirData.byDistance(stations, pos);
        }
        for (var i = 0; i < stations.size(); i++) {
            var s = stations[i];
            var sub = Ui.bandName(Eaqi.band(s));
            if (pos != null) {
                sub = AirData.distanceText(pos, s) + " · " + sub;
            }
            addItem(new WatchUi.MenuItem(s[AirData.NAME] as String, sub, s[AirData.NAME], null));
            if (!auto && s[AirData.NAME].equals(fav)) {
                setFocus(i + 1);
            }
        }
    }
}

// Picking a station makes it the favourite and switches to fixed mode;
// "Nearest" switches back to auto and keeps the favourite as fallback.
class StationMenuDelegate extends WatchUi.Menu2InputDelegate {

    private var _parent as WatchUi.MenuItem?; // settings item whose sublabel shows the choice

    function initialize(parent as WatchUi.MenuItem?) {
        Menu2InputDelegate.initialize();
        _parent = parent;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id == :nearest) {
            Settings.set(Settings.AUTO, true);
        } else {
            Settings.set(AirData.KEY_SELECTED, id);
            Settings.set(Settings.AUTO, false);
        }
        if (_parent != null) {
            _parent.setSubLabel(SettingsMenu.stationLabel());
        }
        AirData.refreshGlance();
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
    }
}
