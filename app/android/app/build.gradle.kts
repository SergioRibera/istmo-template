plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    // Builds the Rust crate for every ABI and build type, links the istmo
    // plugins it depends on (Kotlin sources, manifests, resources, Gradle
    // dependencies) and applies istmo.toml `[app]` (applicationId,
    // version, minSdk, label, icon).
    id("io.github.sergioribera.istmo")
}

// `-Pistmo.abis=arm64-v8a,x86_64` (the release workflow, from nix/targets.nix)
// → one APK per ABI plus a universal one. Without it the local flow
// builds the `abiFilters` below into a single APK.
val releaseAbis = (findProperty("istmo.abis") as String?)
    ?.split(',')
    ?.map { it.trim() }
    ?.filter { it.isNotEmpty() }

// With splits on, ndk.abiFilters stays empty and the istmo plugin falls
// back to `defaultAbis` for the cargo builds.
releaseAbis?.let { abis -> istmo { defaultAbis.set(abis) } }

android {
    namespace  = "{{bundle_id}}"
    compileSdk = 36
    // The NDK cargo links with also strips the packaged libraries; without
    // this Gradle looks for its own default version.
    (System.getenv("ANDROID_NDK_HOME") ?: System.getenv("ANDROID_NDK_ROOT"))
        ?.let { ndk ->
            ndkPath = ndk
            ndkVersion = file("$ndk/source.properties").readLines()
                .first { it.startsWith("Pkg.Revision") }.substringAfter('=').trim()
        }

    defaultConfig {
        targetSdk = 34
        // AGP rejects ndk.abiFilters together with splits.abi.
        if (releaseAbis == null) ndk { abiFilters += setOf("arm64-v8a", "x86_64") }
    }

    splits {
        abi {
            isEnable = releaseAbis != null
            reset()
            releaseAbis?.let { include(*it.toTypedArray()) }
            isUniversalApk = true
        }
    }

    signingConfigs {
        getByName("debug") {
            // Default: `~/.android/debug.keystore`, created when missing.
            System.getenv("ANDROID_DEBUG_KEYSTORE")?.let { storeFile = file(it) }
        }
        // Release signing. Without a keystore release builds are signed with
        // the debug key: they install, but no store takes them.
        System.getenv("ANDROID_RELEASE_KEYSTORE")?.let { keystorePath ->
            create("release") {
                storeFile     = file(keystorePath)
                storePassword = System.getenv("ANDROID_RELEASE_STORE_PASSWORD")
                keyAlias      = System.getenv("ANDROID_RELEASE_KEY_ALIAS")
                keyPassword   = System.getenv("ANDROID_RELEASE_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        getByName("release") {
            isMinifyEnabled = false
            signingConfig = signingConfigs.findByName("release")
                ?: signingConfigs.getByName("debug")
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    packaging { jniLibs { useLegacyPackaging = false } }
}

kotlin {
    compilerOptions { jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17) }
}

dependencies {
    // Kotlin runtime; shares its version with the istmo crates and the Gradle plugin.
    implementation("io.github.sergioribera:istmo-runtime:{{istmo_version}}")
    // `IstmoGameActivity` extends GameActivity.
    implementation("androidx.games:games-activity:4.4.0")
    implementation("androidx.core:core-ktx:1.13.1")
    implementation("androidx.appcompat:appcompat:1.7.0")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.8.1")
}
