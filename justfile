set shell := ["bash", "-cu"]

# Host build. Also runs build.rs, which regenerates the Kotlin / Swift glue.
build:
    cargo build --release

test:
    cargo test --all-targets

fmt:
    cargo fmt --all

lint:
    cargo fmt --all --check
    cargo clippy --all-targets -- -D warnings
{% if is_app %}{% if has_android %}
{% if nix_android %}# Gradle with the SDK, NDK, JDK and Rust of nix/android.nix.
gradle := "nix run .#android --"
{% else %}# The wrapper is not in the repo: `cd android && gradle wrapper` once.
gradle := "./android/gradlew -p android"
{% endif %}
# Debug APK. The `io.github.sergioribera.istmo` Gradle plugin runs cargo
# for every ABI.
build-android:
    {{"{{"}}gradle{{"}}"}} assembleDebug
    @ls android/app/build/outputs/apk/debug/*.apk

# Build the debug APK and install it on the connected device.
install-android: build-android
    adb install -r android/app/build/outputs/apk/debug/app-debug.apk

# Release APKs, one per ABI plus a universal one. Signed with the
# ANDROID_RELEASE_* env vars, else with the debug key.
release-apk abis="arm64-v8a,x86_64":
    {{"{{"}}gradle{{"}}"}} assembleRelease -Pistmo.abis={{"{{"}}abis{{"}}"}}
    @ls android/app/build/outputs/apk/release/*.apk

# Play Store release bundle. Requires the ANDROID_RELEASE_* env vars.
release-android:
    {{"{{"}}gradle{{"}}"}} bundleRelease

# Check the Android toolchain.
doctor-android:
    {{"{{"}}gradle{{"}}"}} istmoDoctor
{% endif %}{% if has_ios %}
# iOS simulator build. `cargo check` writes the xcodegen fragment
# (`istmo-plugins.yml`) before the project is generated; Xcode's pre-build
# phase (`ios/.istmo/build-rust.sh`) then builds the Rust library.
build-ios:
    cargo check
    cd ios && xcodegen generate && \
        xcodebuild -project {{project-name | pascal_case}}App.xcodeproj \
                   -scheme  {{project-name | pascal_case}}App \
                   -destination 'generic/platform=iOS Simulator' build
{% endif %}{% if bundle_desktop %}
# Desktop bundles for the host: every format `nix/targets.nix` lists for it.
bundle-desktop:
    nix build .#bundles

# Windows bundles, cross-built from Linux (x86_64-linux hosts only).
bundle-windows:
    nix build .#windows-bundles
{% endif %}{% if has_desktop %}
# Run the desktop shell (in-process runtime + Rust hosts / emulator thread).
run:
    cargo run
{% endif %}{% endif %}
{% if is_app %}
# The release matrix (nix/targets.nix) as the workflow sees it.
matrix:
    nix run .#matrix | jq .
{% endif %}{% if site %}
# Landing page: refresh its data from nix/targets.nix + the latest release, then serve it.
site:
    cd site && pnpm install && pnpm dev
{% endif %}
