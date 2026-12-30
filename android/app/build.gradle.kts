import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

fun props(path: String) = Properties().apply { rootProject.file(path).takeIf { it.exists() }?.inputStream()?.use { load(it) } }
val keys = props("keystore.properties")
val host = props("../site.properties").getProperty("site", "").trim().removePrefix("https://").substringBefore("/").ifEmpty { "not-set.invalid" }

android {
    namespace = "com.cricloop.app"
    compileSdk = maxOf(flutter.compileSdkVersion, 37)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    signingConfigs {
        // A test key only, so each new test APK installs over the last one. The store version gets its own private key.
        create("test") {
            storeFile = file("test.keystore")
            storePassword = keys.getProperty("storePassword")
            keyAlias = keys.getProperty("keyAlias")
            keyPassword = keys.getProperty("storePassword")
        }
    }

    // Libraries are unpacked at install, the older way that every phone's installer knows.
    packaging { jniLibs { useLegacyPackaging = true } }

    defaultConfig {
        applicationId = "com.cricloop.app"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["host"] = host
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("test")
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

