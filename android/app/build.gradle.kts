import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Kunci release permanen (pola yang sama seperti Suara ASMR):
// build release ditandatangani dengan SATU keystore yang sama di
// semua build GitHub Actions, supaya update bisa install di atas
// versi lama tanpa uninstall. keystore.properties dibuat oleh
// workflow dari GitHub Secret SANKAKU_KEYSTORE_BASE64 (file keystore
// TIDAK pernah masuk repo). Tanpa keystore.properties, fallback ke
// debug seperti template (bisa install, tapi update berikutnya
// "nabrak" kalau kuncinya beda — lihat README).
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("keystore.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(keystorePropertiesFile.inputStream())
}

android {
    namespace = "com.fiz.sankaku.sankaku_app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    signingConfigs {
        create("release") {
            if (keystorePropertiesFile.exists()) {
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
            }
        }
    }

    defaultConfig {
        applicationId = "com.fiz.sankaku.sankaku_app"
        // minSdk 24: video_player + cached_network_image butuh 21+;
        // 24 memberi margin. HP Fiz (Android 15) jauh di atas ini.
        minSdk = 24
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            signingConfig = if (keystorePropertiesFile.exists()) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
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
