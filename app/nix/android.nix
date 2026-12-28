# Android build environment: SDK, NDK, JDK, Gradle and a Rust toolchain with
# the targets of the ABIs in nix/targets.nix.
#
# `gradle` (`nix run .#android -- <task>`) runs Gradle on `android/`, where
# the istmo plugin builds the crate for every ABI; `devShell`
# (`nix develop .#android`) has the same tools for working by hand. Gradle
# downloads its dependencies, so this is not a sandboxed derivation.
{
  pkgs,
  abis,
}:
let
  inherit (pkgs) lib;

  # In step with android/app/build.gradle.kts (`compileSdk`) and
  # android/build.gradle.kts (the build-tools its AGP version defaults to):
  # Gradle cannot install a missing one into the store.
  compileSdk = "36";
  buildToolsVersion = "35.0.0";
  ndkVersion = "29.0.14206865";
  minSdk = toString ((lib.importTOML ../istmo.toml).min_versions.android or 26);

  sdk =
    (pkgs.androidenv.composeAndroidPackages {
      platformVersions = [ compileSdk ];
      buildToolsVersions = [ buildToolsVersion ];
      includeNDK = true;
      ndkVersions = [ ndkVersion ];
      includeEmulator = false;
      includeSystemImages = false;
      includeSources = false;
    }).androidsdk;
  sdkRoot = "${sdk}/libexec/android-sdk";
  ndkRoot = "${sdkRoot}/ndk/${ndkVersion}";
  ndkHost = if pkgs.stdenv.hostPlatform.isDarwin then "darwin-x86_64" else "linux-x86_64";
  ndkBin = "${ndkRoot}/toolchains/llvm/prebuilt/${ndkHost}/bin";

  rustTargets = {
    arm64-v8a = "aarch64-linux-android";
    armeabi-v7a = "armv7-linux-androideabi";
    x86_64 = "x86_64-linux-android";
    x86 = "i686-linux-android";
  };
  targets = map (abi: rustTargets.${abi}) abis;

  toolchain = pkgs.rust-bin.stable.latest.default.override { inherit targets; };

  # The istmo Gradle plugin asks rustup for the installed targets when it
  # finds one, also in ~/.cargo/bin; that one knows nothing of `toolchain`.
  noRustup = pkgs.writeShellScriptBin "rustup" ''
    echo "the Rust toolchain of this environment comes from nix/android.nix" >&2
    exit 1
  '';

  env = {
    ANDROID_HOME = sdkRoot;
    ANDROID_SDK_ROOT = sdkRoot;
    ANDROID_NDK_HOME = ndkRoot;
    ANDROID_NDK_ROOT = ndkRoot;
    ANDROID_JAR = "${sdkRoot}/platforms/android-${compileSdk}/android.jar";
    JAVA_HOME = pkgs.jdk17.home;
    # The aapt2 Gradle downloads is linked against a system glibc, which
    # NixOS does not have.
    GRADLE_OPTS = "-Dorg.gradle.project.android.aapt2FromMavenOverride=${sdkRoot}/build-tools/${buildToolsVersion}/aapt2";
  };

  # Lets `cargo clippy --target aarch64-linux-android` link and compile C
  # without Gradle, which sets the same for its own cargo runs.
  cargoEnv = lib.mergeAttrsList (
    map (
      target:
      let
        name = lib.replaceStrings [ "-" ] [ "_" ] target;
        triple = lib.replaceStrings [ "armv7-" ] [ "armv7a-" ] target;
        clang = "${ndkBin}/${triple}${minSdk}-clang";
      in
      {
        "CC_${name}" = clang;
        "CXX_${name}" = "${clang}++";
        "AR_${name}" = "${ndkBin}/llvm-ar";
        "CARGO_TARGET_${lib.toUpper name}_LINKER" = clang;
      }
    ) targets
  );

  tools = [
    noRustup
    toolchain
    sdk
    pkgs.jdk17
    pkgs.gradle_8
    # Host C compiler for build scripts and proc macros.
    pkgs.stdenv.cc
    pkgs.pkg-config
  ];
in
{
  gradle = pkgs.writeShellApplication {
    name = "android-gradle";
    runtimeInputs = tools;
    runtimeEnv = env;
    text = ''
      if [ ! -f android/settings.gradle.kts ]; then
        echo "run this from the project root" >&2
        exit 1
      fi
      [ "$#" -gt 0 ] || set -- assembleDebug
      exec gradle --no-daemon -p android "$@"
    '';
  };

  devShell = pkgs.mkShell (env // cargoEnv // { packages = tools ++ [ pkgs.just ]; });
}
