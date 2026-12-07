import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
}

android {
    namespace = "app.littlelog.little_log"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "app.littlelog.little_log"
        // Supported Android phones start at Android 13.
        minSdk = 33
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
    }

    // Signing material stays in ignored local files. Never fall back to debug signing.
    if (keystorePropertiesFile.exists()) {
        signingConfigs {
            create("release") {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeFile = rootProject.file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
        buildTypes {
            release {
                signingConfig = signingConfigs.getByName("release")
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

// No task outputs: even an otherwise up-to-date build checks the WHO tables.
val checkWhoGrowth by tasks.registering(Exec::class) {
    val local = Properties()
    rootProject.file("local.properties").inputStream().use { local.load(it) }
    val dart = if (System.getProperty("os.name").startsWith("Windows")) "dart.exe" else "dart"
    commandLine(
        File(local.getProperty("flutter.sdk"), "bin/cache/dart-sdk/bin/$dart"),
        rootProject.file("../scripts/check_who_growth.dart"),
    )
}

tasks.named("preBuild") { dependsOn(checkWhoGrowth) }

dependencies {
    implementation("androidx.core:core:1.17.0")
    // Align Flutter integration_test's debug runner with native UI tests.
    debugImplementation("androidx.test:runner:1.6.2")
    androidTestImplementation("androidx.test:runner:1.6.2")
    androidTestImplementation("androidx.test.ext:junit:1.2.1")
    androidTestImplementation("androidx.test.uiautomator:uiautomator:2.3.0")
    implementation("com.google.android.gms:play-services-auth:21.6.0")
}
