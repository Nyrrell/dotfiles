// Batterie de la souris ATK dans la barre du haut.
// Lance ~/.local/bin/atk-battery toutes les POLL_SECONDS ; sortie "<niveau> <en_charge>".
// L'indicateur est masqué quand aucune souris ne répond (éteinte, dongle débranché…).
//
// Même rendu que la batterie de la manette : on réutilise les widgets et réglages de
// Bluetooth-Battery-Meter (icône + jauge dans la barre, fiche au survol), et on s'ajoute
// aux indicateurs système avec une tuile dans les réglages rapides (clic = relecture).
// Sans cette extension : icône + texte simples, et la tuile.
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import GObject from 'gi://GObject';
import St from 'gi://St';
import Clutter from 'gi://Clutter';

import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';
import * as QuickSettings from 'resource:///org/gnome/shell/ui/quickSettings.js';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';

const POLL_SECONDS = 120;
const DEVICE_NAME = 'Souris ATK';
const BBM_UUID = 'Bluetooth-Battery-Meter@maniacx.github.com';
const BBM_SCHEMA = 'org.gnome.shell.extensions.Bluetooth-Battery-Meter';
const BBM_DEVICE_ICON = 'input-mouse'; // icons/hicolor/scalable/actions/bbm-input-mouse-symbolic.svg
const MODE_WITH_LEVEL = 2;

// Modules et réglages de Bluetooth-Battery-Meter, ou null si l'extension est absente.
async function loadBbm() {
    const dirs = [
        GLib.build_filenamev([GLib.get_user_data_dir(), 'gnome-shell', 'extensions', BBM_UUID]),
        ...GLib.get_system_data_dirs().map(d => GLib.build_filenamev([d, 'gnome-shell', 'extensions', BBM_UUID])),
    ];
    const extPath = dirs.find(d => GLib.file_test(`${d}/lib/widgets/indicatorIconWidget.js`, GLib.FileTest.EXISTS));
    if (!extPath)
        return null;
    try {
        const lib = `file://${extPath}/lib`;
        const [{IndicatorIconWidget}, {OnHoverMenu}, data, colors] = await Promise.all([
            import(`${lib}/widgets/indicatorIconWidget.js`),
            import(`${lib}/widgets/onHoverMenu.js`),
            import(`${lib}/dataHandler.js`),
            import(`${lib}/widgets/colorHelpers.js`),
        ]);
        const source = Gio.SettingsSchemaSource.new_from_directory(
            `${extPath}/schemas`, Gio.SettingsSchemaSource.get_default(), false);
        const settings = new Gio.Settings({settings_schema: source.lookup(BBM_SCHEMA, true)});
        // Mêmes champs que bluetoothToggle.js de Bluetooth-Battery-Meter
        const widgetInfo = {
            extPath,
            isUnlockSession: false,
            levelIndicatorType: settings.get_int('level-indicator-type'),
            levelBarPosition: settings.get_int('level-bar-position'),
            levelIndicatorColor: settings.get_int('level-indicator-color'),
            levelIndicatorCustomColors: settings.get_strv('level-indicator-custom-colors'),
            circleWidgetColor: settings.get_int('circle-widget-color'),
            circleWidgetCustomColors: settings.get_strv('circle-widget-custom-colors'),
            accentColor: colors.getAccentColor(),
        };
        const gIcon = name => Gio.icon_new_for_string(`${extPath}/icons/hicolor/scalable/actions/${name}`);
        return {IndicatorIconWidget, OnHoverMenu, data, settings, widgetInfo, gIcon};
    } catch (e) {
        console.warn(`atk-battery: Bluetooth-Battery-Meter inutilisable, affichage simple (${e})`);
        return null;
    }
}

const StatusTile = GObject.registerClass(
class StatusTile extends QuickSettings.QuickToggle {
    _init(onClick) {
        super._init({title: DEVICE_NAME, iconName: 'input-mouse-symbolic', toggleMode: false});
        this.connect('clicked', onClick);
    }

    update(level, charging) {
        this.subtitle = `${level} %${charging ? ' · en charge' : ''}`;
        this.checked = charging;
    }
});

const Indicator = GObject.registerClass(
class Indicator extends QuickSettings.SystemIndicator {
    _init(bbm, onClick) {
        super._init();
        this._bbm = bbm;
        this._bin = new St.Bin({style_class: 'system-status-icon'});
        this.add_child(this._bin);

        if (bbm) {
            this._level = new bbm.IndicatorIconWidget(bbm.settings, this._bin,
                MODE_WITH_LEVEL, BBM_DEVICE_ICON, bbm.widgetInfo);
            this._bin.set_child(this._level);
            // La taille d'icône du thème n'est connue qu'une fois le style appliqué
            this._bin.connectObject('style-changed', () => {
                const [found, size] = this._bin.get_theme_node().lookup_length('icon-size', false);
                if (found)
                    this._level.setIconSize(size);
            }, this);

            // Fiche au survol (image, cercle de batterie, éclair en charge), si activée dans BBM
            const config = bbm.data.createConfig();
            config.commonIcon = config.albumArtIcon = config.battery1Icon = BBM_DEVICE_ICON;
            this._props = bbm.data.createProperties();
            this._dataHandler = new bbm.data.DataHandler(config, this._props);
            if (bbm.settings.get_boolean('enable-on-hover-mode')) {
                this._hoverMenu = new bbm.OnHoverMenu(this, bbm.settings, bbm.gIcon,
                    'atk-mouse', DEVICE_NAME, bbm.widgetInfo, this._dataHandler);
            }
        } else {
            const box = new St.BoxLayout();
            box.add_child(new St.Icon({icon_name: 'input-mouse-symbolic', style_class: 'system-status-icon'}));
            this._label = new St.Label({y_align: Clutter.ActorAlign.CENTER});
            box.add_child(this._label);
            this._bin.set_child(box);
            this._bin.style_class = null;
        }

        this._tile = new StatusTile(onClick);
        this._tile.connect('destroy', () => (this._tile = null)); // détruite avec le menu à la fermeture
        this.quickSettingsItems.push(this._tile);
        this.setAvailable(false);

        this.connect('destroy', () => {
            this._hoverMenu?.destroy();
            this._hoverMenu = null;
            this._tile?.destroy();
        });
    }

    setAvailable(available) {
        this._bin.visible = available;
        if (this._tile)
            this._tile.visible = available;
        this._syncIndicatorsVisible();
    }

    update(level, charging) {
        if (this._level) {
            this._level.updateValues(level);
            this._dataHandler.setProps({
                ...this._props,
                computedBatteryLevel: level,
                battery1Level: level,
                battery1Status: charging ? 'charging' : 'discharging',
            });
        } else {
            this._label.text = `${level} %${charging ? ' ⚡' : ''}`;
        }
        this._tile?.update(level, charging);
        this.setAvailable(true);
    }
});

export default class AtkBatteryExtension extends Extension {
    enable() {
        this._cmd = GLib.build_filenamev([GLib.get_home_dir(), '.local', 'bin', 'atk-battery']);
        this._cancellable = new Gio.Cancellable();
        const cancellable = this._cancellable;
        loadBbm().then(bbm => {
            if (cancellable.is_cancelled())
                return;
            this._indicator = new Indicator(bbm, () => this._refresh());
            Main.panel.statusArea.quickSettings.addExternalIndicator(this._indicator);
            this._refresh();
            this._timer = GLib.timeout_add_seconds(GLib.PRIORITY_DEFAULT, POLL_SECONDS, () => {
                this._refresh();
                return GLib.SOURCE_CONTINUE;
            });
        });
    }

    disable() {
        if (this._timer)
            GLib.source_remove(this._timer);
        this._timer = null;
        this._cancellable?.cancel();
        this._cancellable = null;
        this._indicator?.destroy();
        this._indicator = null;
    }

    _refresh() {
        let proc;
        try {
            proc = Gio.Subprocess.new([this._cmd], Gio.SubprocessFlags.STDOUT_PIPE | Gio.SubprocessFlags.STDERR_SILENCE);
        } catch (e) {
            this._indicator.setAvailable(false);
            return;
        }
        const indicator = this._indicator;
        proc.communicate_utf8_async(null, this._cancellable, (p, res) => {
            try {
                const [, out] = p.communicate_utf8_finish(res);
                const [level, charging] = (out ?? '').trim().split(/\s+/).map(Number);
                if (p.get_successful() && Number.isFinite(level))
                    indicator.update(level, charging === 1);
                else
                    indicator.setAvailable(false);
            } catch (e) {
                // annulé (disable) ou indicateur détruit : rien à faire
            }
        });
    }
}
