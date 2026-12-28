# {{project-name}}

{{description}}
{% if is_app %}
Multi-platform application built on [istmo](https://crates.io/crates/istmo):
one Rust crate drives {% if has_android %}Android {% endif %}{% if has_ios %}iOS {% endif %}{% if has_desktop %}desktop{% endif %}.
{% else %}
[istmo](https://crates.io/crates/istmo) plugin crate: an async Rust trait
(`src/lib.rs`) backed by native code (`native/`).
{% endif %}
Author: {{author_name}} <{{author_email}}>
License: {{crate_license}}

## Selected features

- Archetype: `{{kind}}`
- Platforms: {% if has_android %}android {% endif %}{% if has_ios %}ios {% endif %}{% if has_desktop %}desktop{% endif %}
- CI: {% if ci_github %}github-actions {% endif %}{% if ci_gitlab %}gitlab-ci{% endif %}
{%- if is_app %}
- Plugins: {% if plugin_app_lifecycle %}AppLifecycle {% endif %}{% if plugin_deep_links %}DeepLinks {% endif %}{% if plugin_safe_area %}SafeArea {% endif %}{% if plugin_google_sign_in %}istmo-google-sign-in {% endif %}{% if plugin_data_store %}istmo-data-store {% endif %}{% if plugin_biometric %}istmo-biometric {% endif %}{% if plugin_share %}istmo-share {% endif %}{% if plugin_file_picker %}istmo-file-picker {% endif %}{% if plugin_opener %}istmo-opener {% endif %}{% if plugin_camera %}istmo-camera {% endif %}{% if plugin_barcode_scanner %}istmo-barcode-scanner {% endif %}{% if plugin_notifications %}istmo-notifications {% endif %}{% if plugin_clipboard %}istmo-clipboard {% endif %}{% if plugin_web_auth %}istmo-web-auth {% endif %}{% if plugin_webview %}istmo-webview {% endif %}{% if plugin_launcher_actions %}istmo-launcher-actions {% endif %}{% if plugin_live_activity %}istmo-live-activity {% endif %}{% if plugin_autostart %}istmo-autostart {% endif %}{% if plugin_tray %}istmo-tray {% endif %}
- UI framework: `{{ui_framework}}` (see `src/app.rs`)
- Desktop packaging: {% if bundle_desktop %}nix-bundle-app (`nix build .#bundles`, every format of `nix/targets.nix` for the host){% else %}not configured{% endif %}
- Android build: {% if nix_android %}Nix (`nix run .#android`){% elsif has_android %}SDK, NDK, JDK 17 and Gradle of the host{% else %}none{% endif %}
{%- endif %}
- Publish targets: {% if publish_github %}github-release {% endif %}{% if publish_play %}play-store {% endif %}{% if publish_appstore %}app-store {% endif %}{% if publish_crates %}crates.io{% endif %}

Requires Rust 1.89 or newer.
{% if is_app %}
## Quickstart

```sh
cargo build         # also runs build.rs: Kotlin / Swift glue, istmo doctor
{% if has_desktop %}git add Cargo.lock   # Nix builds and releases read the locked versions
{% endif %}{% if has_desktop %}just run            # desktop shell
{% endif %}{% if has_android %}just build-android  # debug APK (Gradle runs cargo for every ABI)
{% endif %}{% if has_ios %}just build-ios      # xcodegen + simulator build (Xcode runs cargo)
{% endif %}{% if bundle_desktop %}just bundle-desktop # deb/rpm/appimage/dmg/msi via nix-bundle-app
{% endif %}```

## How it fits together

- `istmo.toml` is the single source of truth for the app id, name,
  version, icon and minimum OS versions.
- `build.rs` (`istmo_build::emit()`) runs on every cargo build. It reads
  `istmo.toml` and the manifest of every istmo plugin crate the app
  depends on, and generates the native glue: dispatchers, codecs and an
  `IstmoPluginRegistry` that registers every plugin backend. Warnings
  prefixed `istmo doctor:` point at setup mistakes.
- `src/lib.rs` declares the runtime (`istmo::runtime!`) and the
  `#[istmo::mobile_app]` entry point. Plugin crates are wired
  automatically; built-in `istmo::plugins` clients are listed there.
- `src/app.rs` holds the shared app state and UI.
{%- if has_desktop %}
- `src/main.rs` + `src/desktop.rs` run the same app on an in-process runtime;
  plugins with a desktop backend run in-process, calls to the others fail
  with a log line until you emulate them.
{%- endif %}
{%- if has_android %}
- `android/` is a plain Gradle project. The `io.github.sergioribera.istmo`
  plugin builds the crate for every ABI, links the plugins' Kotlin sources,
  manifests and dependencies, and applies `[app]`. The launcher activity is
  `dev.istmo.runtime.IstmoGameActivity`; subclass it to add Kotlin code.
  See [Building an APK](#building-an-apk).
{%- endif %}
{%- if has_ios %}
- `ios/` is an xcodegen project. Run one `cargo build` (or `cargo check`)
  before `xcodegen generate`: it writes `ios/{{project-name | pascal_case}}App/istmo-plugins.yml`
  (plugin sources, app identity, link settings, the cargo pre-build phase)
  and `ios/.istmo/`. `main.swift` is `IstmoApp.run()`.
{%- endif %}

{%- if has_android %}

## Building an APK
{% if nix_android %}
`nix/android.nix` pins the SDK, NDK, JDK, Gradle and Rust, so Nix is the
only requirement (x86_64 Linux or macOS). Flakes only see tracked files:

```sh
git add -A
just build-android     # or: nix run .#android -- assembleDebug
just install-android   # builds it and runs `adb install`
```

`nix develop .#android` opens a shell with the same tools, `adb`
included, for running `gradle` in `android/` by hand. The first run
downloads the SDK and NDK (several GB).
{% else %}
Needs the Android SDK (platform 36, build tools 35.0.0, an NDK), JDK 17,
Gradle 8.11.1 or newer for the first step, and the Rust targets:

```sh
rustup target add aarch64-linux-android x86_64-linux-android
(cd android && gradle wrapper)   # once: the repo ships no wrapper
just doctor-android              # checks the toolchain
just build-android
just install-android             # builds it and runs `adb install`
```
{% endif %}
The APK is `android/app/build/outputs/apk/debug/app-debug.apk`.
`just release-apk` builds one release APK per ABI plus a universal one in
`android/app/build/outputs/apk/release/`. They are signed with
`ANDROID_RELEASE_KEYSTORE`, `ANDROID_RELEASE_STORE_PASSWORD`,
`ANDROID_RELEASE_KEY_ALIAS` and `ANDROID_RELEASE_KEY_PASSWORD` when set,
else with the debug key: fine for trying them out, refused by stores.
{%- endif %}

Adding a plugin crate is a `cargo add istmo-<plugin>`: the next build
wires its client in Rust and registers its native backend.
{% else %}
## Layout

- `src/lib.rs` — the `#[istmo::plugin]` trait, its config and error types.
  The macro emits `{{crate_name | pascal_case}}Client` (Rust callers) and
  `{{crate_name | pascal_case}}Host` (a Rust implementation, e.g. for
  desktop).
- `istmo.toml` — plugin id, client type, native backends and native
  dependencies. `build.rs` (`istmo_build::emit()`) hands it, plus the
  contract extracted from `src/lib.rs`, to every app that depends on this
  crate.
{%- if has_android %}
- `native/android/` — the reference Android backend, in the Kotlin
  package `android_package` names. The `io.github.sergioribera.istmo`
  Gradle plugin compiles it into every app that depends on this crate,
  next to the dispatcher and types the app's build generates into the
  same package.
{%- endif %}
{%- if has_ios %}
- `native/ios/` — the reference iOS backend, added to the app target by
  the generated `istmo-plugins.yml` xcodegen fragment.
{%- endif %}
{%- if has_android or has_ios %}
- Apps register the backends through their generated
  `IstmoPluginRegistry`; set `auto_register = false` in `istmo.toml` when
  each app has to construct the backend itself.
{%- endif %}
{%- unless has_android and has_ios %}
- Platforms without a reference backend: the app implements the
  generated `{{crate_name | pascal_case}}Factory` as
  `{{crate_name | pascal_case}}FactoryImpl`, or hosts the trait in Rust
  with `{{crate_name | pascal_case}}Host`.
{%- endunless %}
- `tests/smoke.rs` — the client against an in-memory Rust host.

```sh
just test
just lint
```
{% endif %}{% if is_app and publish_github %}
## Releases

`nix/targets.nix` lists what gets built: desktop systems and their
formats{% if has_android %}, and the Android ABIs{% endif %}. `nix run .#matrix` turns it into the
matrix `.github/workflows/release.yml` fans out over, so shipping a new
format is a change to that file only.

Pushing a `v*` tag (its version must match `Cargo.toml`):
{% if bundle_desktop %}
- builds every desktop format with Nix and nix-bundle-app on each system
  (Windows is cross-built from Linux with the MSVC SDK, `nix/windows.nix`);{% endif %}{% if has_android %}
- builds one APK per ABI plus a universal one (`-Pistmo.abis`), signed with
  the release key when the `ANDROID_KEYSTORE_B64` / `ANDROID_STORE_PASSWORD` /
  `ANDROID_KEY_ALIAS` / `ANDROID_KEY_PASSWORD` secrets exist;{% endif %}
- publishes the GitHub release with `SHA256SUMS`, notes from git-cliff
  (`cliff.toml`; a hand-written `release-notes/<tag>.md` wins) and
  `latest.json`: every file with platform, arch, kind, size and sha256,
  ready for an in-app update check. Tags with a `-` are pre-releases.
{% if site %}
`site/` is the landing page: it offers the file for the visitor's
platform, reading the formats from `nix/targets.nix` and the files from
the newest release. See `site/README.md`.
{% endif %}{% endif %}
## Continuous integration
{% if ci_github %}
`.github/workflows/ci.yml` runs `cargo fmt --check`, `cargo clippy` and
`cargo test --all-targets`, plus an MSRV check{% if is_app and has_android %}, an Android APK build{% endif %}{% if is_app and has_ios %}, an iOS simulator build{% endif %}. Release
workflows fire on `v*` tags.
{% endif %}{% if ci_gitlab %}
`.gitlab-ci.yml` runs `cargo fmt --check`, `cargo clippy` and
`cargo test --all-targets` on the MSRV image{% if is_app and has_android %}, builds the debug APK{% endif %}{% if is_app and has_ios %}, builds the iOS app on a macOS runner{% endif %}{% if bundle_desktop %}, builds the desktop bundle{% endif %}{% if publish_crates %}, and publishes to crates.io on `v*` tags{% endif %}.
{% endif %}
