import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

class SettingsMenu extends WatchUi.Menu2 {

    function initialize() {
        Menu2.initialize({ :title => str(Rez.Strings.Settings) });
        addItem(new WatchUi.MenuItem(str(Rez.Strings.Trends), null, :trends, null));
        addItem(new WatchUi.MenuItem(str(Rez.Strings.Station), stationLabel(), :station, null));
        addItem(new WatchUi.ToggleMenuItem(str(Rez.Strings.SkipOffline), null, :skip,
            Settings.get(Settings.SKIP_OFFLINE) as Boolean, null));
        addItem(new WatchUi.MenuItem(str(Rez.Strings.MaxDistance), kmLabel(Settings.get(Settings.MAX_KM)), :maxKm, null));
        addItem(new WatchUi.MenuItem(str(Rez.Strings.Headline),
            AirData.HEADLINE_LABELS[Settings.get(Settings.HEADLINE)] as String, :headline, null));
        addItem(new WatchUi.MenuItem(str(Rez.Strings.Refresh), minLabel(Settings.get(Settings.REFRESH)), :refresh, null));
    }

    static function str(id as ResourceId) as String {
        return WatchUi.loadResource(id) as String;
    }

    static function stationLabel() as String {
        var fav = Storage.getValue(AirData.KEY_SELECTED);
        return (Settings.get(Settings.AUTO) || fav == null) ? str(Rez.Strings.Nearest) : fav as String;
    }

    static function kmLabel(km as Number) as String {
        return km == 0 ? str(Rez.Strings.Off) : km + " km";
    }

    static function minLabel(minutes as Number) as String {
        return minutes == 0 ? str(Rez.Strings.Off) : Lang.format(str(Rez.Strings.AgeMin), [minutes]);
    }
}

class SettingsMenuDelegate extends WatchUi.Menu2InputDelegate {

    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id == :trends) {
            openTrends(0, WatchUi.SLIDE_LEFT);
        } else if (id == :station) {
            WatchUi.pushView(new StationMenu(), new StationMenuDelegate(item), WatchUi.SLIDE_LEFT);
        } else if (id == :skip) {
            Settings.set(Settings.SKIP_OFFLINE, (item as WatchUi.ToggleMenuItem).isEnabled());
            AirData.refreshGlance();
        } else if (id == :maxKm) {
            var labels = [] as Array<String>;
            for (var i = 0; i < Settings.KM_CHOICES.size(); i++) {
                labels.add(SettingsMenu.kmLabel(Settings.KM_CHOICES[i]));
            }
            choose(item, Settings.MAX_KM, Settings.KM_CHOICES, labels);
        } else if (id == :headline) {
            choose(item, Settings.HEADLINE, [0, 1, 2], AirData.HEADLINE_LABELS);
        } else if (id == :refresh) {
            var labels = [] as Array<String>;
            for (var i = 0; i < Settings.REFRESH_CHOICES.size(); i++) {
                labels.add(SettingsMenu.minLabel(Settings.REFRESH_CHOICES[i]));
            }
            choose(item, Settings.REFRESH, Settings.REFRESH_CHOICES, labels);
        }
    }

    private function choose(item as WatchUi.MenuItem, key as String, values as Array, labels as Array<String>) as Void {
        var menu = new WatchUi.Menu2({ :title => item.getLabel() });
        var current = Settings.get(key);
        for (var i = 0; i < values.size(); i++) {
            menu.addItem(new WatchUi.MenuItem(labels[i], null, values[i], null));
            if (values[i] == current) {
                menu.setFocus(i);
            }
        }
        WatchUi.pushView(menu, new ChoiceDelegate(item, key), WatchUi.SLIDE_LEFT);
    }
}

// One-of-N setting: stores the picked value and shows it as the parent item's sublabel
class ChoiceDelegate extends WatchUi.Menu2InputDelegate {

    private var _parent as WatchUi.MenuItem;
    private var _key as String;

    function initialize(parent as WatchUi.MenuItem, key as String) {
        Menu2InputDelegate.initialize();
        _parent = parent;
        _key = key;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        Settings.set(_key, item.getId());
        _parent.setSubLabel(item.getLabel());
        AirData.refreshGlance();
        WatchUi.popView(WatchUi.SLIDE_RIGHT);
    }
}
