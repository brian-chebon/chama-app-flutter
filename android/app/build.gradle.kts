import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// The Play upload key (docs/SETUP.md §8). android/key.properties and the keystore never enter git; CI writes them from
// secrets in Phase 4.
val uploadKey = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}

android {
    namespace = "io.github.brianchebon.chama_ledger"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Permanent after the first Play upload. The demo and dev flavors add a suffix (below).
        applicationId = "io.github.brianchebon.chama_ledger"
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
        // The platform's domain, for join links (SPEC §3.11): -PappLinkHost=chama.example.org, or the same line in
        // android/gradle.properties. It must serve /.well-known/assetlinks.json naming this app.
        manifestPlaceholders["appLinkHost"] = providers.gradleProperty("appLinkHost").getOrElse("chama.example.com")
    }

    // Generates the per-flavor app_name string below. AGP 9 turns this off by default.
    buildFeatures {
        resValues = true
    }

    // docs/adr/0004-flavors-and-demo-mode.md. Each flavor pairs with lib/main_<flavor>.dart:
    // flutter run --flavor demo -t lib/main_demo.dart. The suffixes let all three sit side by side on one phone.
    flavorDimensions += "env"
    productFlavors {
        create("demo") {
            dimension = "env"
            applicationIdSuffix = ".demo"
            versionNameSuffix = "-demo"
            resValue("string", "app_name", "Chama Demo")
        }
        create("dev") {
            dimension = "env"
            applicationIdSuffix = ".dev"
            versionNameSuffix = "-dev"
            resValue("string", "app_name", "Chama Dev")
        }
        create("prod") {
            dimension = "env"
            resValue("string", "app_name", "Chama Ledger")
        }
    }

    signingConfigs {
        if (!uploadKey.isEmpty) {
            create("upload") {
                storeFile = file(uploadKey.getProperty("storeFile"))
                storePassword = uploadKey.getProperty("storePassword")
                keyAlias = uploadKey.getProperty("keyAlias")
                keyPassword = uploadKey.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            // The upload key when android/key.properties exists. Otherwise the debug key, so CI and
            // `flutter run --release` still work; Play refuses a debug-signed bundle, so it can't reach the store.
            signingConfig = signingConfigs.findByName("upload") ?: signingConfigs.getByName("debug")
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
    // SMS User Consent for the sign-in code (docs/native.md): no READ_SMS permission.
    implementation("com.google.android.gms:play-services-auth-api-phone:18.3.1")
    // ContextCompat.registerReceiver with a permission and RECEIVER_EXPORTED (core 1.9+).
    implementation("androidx.core:core-ktx:1.13.1")
}
