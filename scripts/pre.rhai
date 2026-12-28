// pre-generate hook: normalize inputs and derive convenience flags for
// downstream liquid templates + the post-generate cleanup pass.

let kind      = variable::get("kind");
let platforms = variable::get("platforms");
let picked    = variable::get("plugins");
let publish   = variable::get("publish_targets");
let ci        = variable::get("ci");

fn contains(arr, needle) {
    for entry in arr {
        if entry == needle { return true; }
    }
    false
}

// Desktop-only plugins need the desktop shell.
let desktop_only = ["autostart", "tray"];
let plugins = [];
for p in picked {
    if contains(desktop_only, p) && !contains(platforms, "desktop") {
        print("note: the " + p + " plugin needs the desktop platform; skipped");
    } else {
        plugins.push(p);
    }
}

// archetype flags
variable::set("is_app",    kind == "app");
variable::set("is_plugin", kind == "plugin");

// platform flags
variable::set("has_android", contains(platforms, "android"));
variable::set("has_ios",     contains(platforms, "ios"));
variable::set("has_desktop", contains(platforms, "desktop"));

// initial plugin flags (app archetype only)
variable::set("plugin_app_lifecycle",  contains(plugins, "app_lifecycle"));
variable::set("plugin_deep_links",     contains(plugins, "deep_links"));
variable::set("plugin_safe_area",      contains(plugins, "safe_area"));
variable::set("plugin_google_sign_in", contains(plugins, "google_sign_in"));
variable::set("plugin_data_store",     contains(plugins, "data_store"));
variable::set("plugin_biometric",      contains(plugins, "biometric"));
variable::set("plugin_share",          contains(plugins, "share"));
variable::set("plugin_file_picker",    contains(plugins, "file_picker"));
variable::set("plugin_opener",         contains(plugins, "opener"));
variable::set("plugin_camera",         contains(plugins, "camera"));
variable::set("plugin_barcode_scanner", contains(plugins, "barcode_scanner"));
variable::set("plugin_notifications", contains(plugins, "notifications"));
variable::set("plugin_clipboard", contains(plugins, "clipboard"));
variable::set("plugin_web_auth", contains(plugins, "web_auth"));
variable::set("plugin_webview", contains(plugins, "webview"));
variable::set("plugin_launcher_actions", contains(plugins, "launcher_actions"));
variable::set("plugin_live_activity", contains(plugins, "live_activity"));
variable::set("plugin_autostart", contains(plugins, "autostart"));
variable::set("plugin_tray", contains(plugins, "tray"));

// plugin crates every target depends on, and the ones with a Rust desktop
// host (all but Google sign-in)
let host_plugins  = ["data_store", "biometric", "share", "file_picker", "opener", "camera", "barcode_scanner", "notifications", "clipboard", "web_auth", "webview", "launcher_actions", "live_activity"];
let crate_plugins = host_plugins + ["google_sign_in"];
host_plugins += desktop_only;
let any_crate = false;
let any_host  = false;
for p in crate_plugins { if contains(plugins, p) { any_crate = true; } }
for p in host_plugins  { if contains(plugins, p) { any_host = true; } }
variable::set("plugin_crates", any_crate);
variable::set("desktop_hosts", any_host);

// plugin crates with a dependency of their own on desktop targets
let desktop_deps = false;
for p in ["autostart", "camera", "tray", "web_auth", "webview"] {
    if contains(plugins, p) { desktop_deps = true; }
}
variable::set("desktop_plugin_deps", desktop_deps && contains(platforms, "desktop"));

// publish targets. GitHub releases ship app builds; Play and the App Store
// need their platform. A plugin publishes to crates.io.
let publish_github   = contains(publish, "github_release") && kind == "app";
let publish_play     = contains(publish, "play_store") && kind == "app" && contains(platforms, "android");
let publish_appstore = contains(publish, "app_store") && kind == "app" && contains(platforms, "ios");
if contains(publish, "github_release") && !publish_github { print("note: github_release ignored for the plugin archetype"); }
if contains(publish, "play_store") && !publish_play { print("note: play_store needs the app archetype with android"); }
if contains(publish, "app_store") && !publish_appstore { print("note: app_store needs the app archetype with ios"); }
variable::set("publish_github",   publish_github);
variable::set("publish_play",     publish_play);
variable::set("publish_appstore", publish_appstore);
variable::set("publish_crates",   contains(publish, "crates_io"));

// ci providers
variable::set("ci_github", contains(ci, "github"));
variable::set("ci_gitlab", contains(ci, "gitlab"));

// nix-bundle only makes sense for desktop apps
let use_bundle = variable::get("use_nix_bundle") == true
    && contains(platforms, "desktop")
    && kind == "app";
variable::set("bundle_desktop", use_bundle);

// Android SDK, NDK, JDK, Gradle and Rust targets from the flake.
let nix_android = variable::get("use_nix_android") == true
    && contains(platforms, "android")
    && kind == "app";
if variable::get("use_nix_android") == true && !nix_android {
    print("note: use_nix_android needs the app archetype with android");
}
variable::set("nix_android", nix_android);

// The site lists the files of the app's GitHub releases and deploys from
// the release workflow: app + github_release + GitHub CI.
let site = variable::get("site") == true && publish_github && contains(ci, "github");
if variable::get("site") == true && !site {
    print("note: site needs the app archetype, the github_release target and GitHub CI");
}
variable::set("site", site);

// crates_io publishing is only offered for plugins
if kind != "plugin" && contains(publish, "crates_io") {
    print("note: crates_io publish target ignored for app archetype");
    variable::set("publish_crates", false);
}

