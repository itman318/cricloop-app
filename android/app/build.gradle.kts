import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

fun props(path: String) = Properties().apply { rootProject.file(path).takeIf { it.exists() }?.inputStream()?.use { load(it) } }
val adApp = props("../ads.properties").getProperty("app", "").trim().ifEmpty { "ca-app-pub-3940256099942544~3347511713" } // Google's own number for test ads
val host = props("../site.properties").getProperty("site", "").trim().removePrefix("https://").substringBefore("/").ifEmpty { "not-set.invalid" }

android {
    namespace = "com.cricloop.app"
    compileSdk = maxOf(flutter.compileSdkVersion, 37)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true // the reminders need it
    }

    signingConfigs {
        // A public key for test builds only, so each new test APK installs over the last one.
        // Never use it for a real release: the store version gets its own private key, outside this repository.
        create("test") {
            storeFile = file("test.keystore")
            storePassword = "android"
            keyAlias = "test"
            keyPassword = "android"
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
        manifestPlaceholders["adApp"] = adApp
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

dependencies {
    implementation("androidx.core:core-ktx:1.15.0")
    implementation(platform("com.google.firebase:firebase-bom:33.7.0"))
    implementation("com.google.firebase:firebase-common")
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
