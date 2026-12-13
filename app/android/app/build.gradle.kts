plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.hiro.yura"
    // Newer plugins (alarms, permissions, androidx.core) need Android 37 to build.
    // This doesn't change which phones can install Yura (that's minSdk).
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // Needed by the alarms plugin (flutter_local_notifications).
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.hiro.yura"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // Phones only (no x86 emulator parts): the voice checker's parts are big.
        ndk {
            abiFilters += listOf("armeabi-v7a", "arm64-v8a")
        }
    }

    // Native parts packed small in the APK (a smaller download); Android
    // unpacks them when installing.
    packaging {
        jniLibs {
            useLegacyPackaging = true
        }
    }

    // The same signing key every build, so new versions install over old ones
    // (keeping Yura's memories). The key comes from a GitHub secret; without it
    // the build falls back to a throwaway debug key.
    signingConfigs {
        create("yura") {
            val ks = System.getenv("YURA_KEYSTORE_PATH")
            if (ks != null && file(ks).exists()) {
                storeFile = file(ks)
                storePassword = System.getenv("YURA_KEYSTORE_PASSWORD")
                keyAlias = "yura"
                keyPassword = System.getenv("YURA_KEYSTORE_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (System.getenv("YURA_KEYSTORE_PATH") != null) signingConfigs.getByName("yura") else signingConfigs.getByName("debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
