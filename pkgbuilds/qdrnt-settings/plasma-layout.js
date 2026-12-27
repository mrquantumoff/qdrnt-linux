// qdrnt layout: a top bar (workspaces, app menu, centred clock, tray, power)
// and a floating dock at the bottom that moves away from windows.

var INSTALLED = [
    "zen.desktop",
    "org.kde.kwi.desktop",
    "discord.desktop",
    "org.telegram.desktop.desktop",
    "zapfast.desktop",
    "cider.desktop",
    "com.spotify.Client.desktop",
    "steam.desktop",
    "com.heroicgameslauncher.hgl.desktop",
    "epic-games-launcher.desktop",
    "org.kde.discover.desktop",
    "proton-pass.desktop",
    "proton.vpn.app.gtk.desktop",
    "dev.zed.Zed.desktop",
    "systemsettings.desktop",
    "org.kde.dolphin.desktop"
];

// The live ISO, which is the only place with the installer, pins just the essentials
var LIVE = [
    "qdrnt-install.desktop",
    "zen.desktop",
    "org.kde.dolphin.desktop",
    "org.kde.kwi.desktop",
    "systemsettings.desktop"
];

var LAUNCHERS = (applicationExists("qdrnt-install.desktop") ? LIVE : INSTALLED).filter(function (id) {
    return applicationExists(id); // a pinned app that is missing shows as an empty icon
}).map(function (id) { return "applications:" + id; });

panels().forEach(function (p) { p.remove(); });

var WALLPAPER = "@WALLPAPER@";
if (WALLPAPER) {
    desktopsForActivity(currentActivity()).forEach(function (d) {
        d.wallpaperPlugin = WALLPAPER;
    });
}

var top = new Panel;
top.location = "top";
top.height = 40;
top.floating = true;
top.lengthMode = "fill";
top.hiding = "none";
top.opacity = "adaptive";

top.addWidget("org.kde.plasma.pager");
top.addWidget("org.kde.plasma.appmenu");
top.addWidget("org.kde.plasma.panelspacer");

var clock = top.addWidget("org.kde.plasma.digitalclock");
clock.currentConfigGroup = ["Appearance"];
clock.writeConfig("autoFontAndSize", false);
clock.writeConfig("fontFamily", "Fira Sans");
clock.writeConfig("fontSize", 14);
clock.writeConfig("fontStyleName", "Regular");
clock.writeConfig("fontWeight", 400);
clock.writeConfig("use24hFormat", 2);
clock.writeConfig("showDate", true);
clock.writeConfig("dateDisplayFormat", 1);
clock.writeConfig("dateFormat", "custom");
clock.writeConfig("customDateFormat", "MMM d");

top.addWidget("org.kde.plasma.panelspacer");
top.addWidget("org.kde.plasma.systemtray");

var power = top.addWidget("org.kde.plasma.lock_logout");
power.currentConfigGroup = ["General"];
power.writeConfig("show_lockScreen", false);
power.writeConfig("show_requestLogout", false);
power.writeConfig("show_requestLogoutScreen", true);

var dock = new Panel;
dock.location = "bottom";
dock.height = 50;
dock.floating = true;
dock.lengthMode = "fit";
dock.alignment = "center";
dock.hiding = "dodgewindows";
dock.opacity = "opaque";

var menu = dock.addWidget("org.kde.plasma.kickoff");
menu.currentConfigGroup = ["General"];
menu.writeConfig("icon", "org.cachyos.hello");
menu.writeConfig("useCustomButtonImage", true);
menu.writeConfig("customButtonImage", "org.cachyos.hello");
menu.globalShortcut = "Meta+A";

var tasks = dock.addWidget("org.kde.plasma.icontasks");
tasks.currentConfigGroup = ["General"];
tasks.writeConfig("launchers", LAUNCHERS);
