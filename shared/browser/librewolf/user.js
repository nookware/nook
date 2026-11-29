// nook — LibreWolf prefs (shared/browser/librewolf.sh puts these between the nook markers in user.js)
user_pref("toolkit.legacyUserProfileCustomizations.stylesheets", true);
user_pref("layout.css.prefers-color-scheme.content-override", 0);
user_pref("browser.theme.content-theme", 0);
user_pref("browser.theme.toolbar-theme", 0);
user_pref("browser.compactmode.show", true);
user_pref("browser.uidensity", 1);
user_pref("browser.newtabpage.activity-stream.showSponsoredTopSites", false);
// vertical tabs, collapsed to icons; hovering the bar expands it
user_pref("sidebar.revamp", true);
user_pref("sidebar.verticalTabs", true);
user_pref("sidebar.visibility", "expand-on-hover");
// keep sign-ins: LibreWolf deletes cookies and site data on every close by default; the cache still goes.
// For the stricter way, untick this in Settings and allow only some sites under Manage Exceptions.
user_pref("privacy.clearOnShutdown_v2.cookiesAndStorage", false);
user_pref("privacy.clearOnShutdown.cookies", false);
user_pref("privacy.clearOnShutdown.offlineApps", false);
user_pref("privacy.clearOnShutdown.sessions", false);
