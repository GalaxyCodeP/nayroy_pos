import java.security.KeyStore
import java.security.MessageDigest

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val posStore = file(System.getProperty("user.home") + "/.android/debug.keystore")
val posTrial = providers.gradleProperty("lanTrial").orNull == "true"
val checkPosSigningKey = tasks.register("checkPosSigningKey") {
    doLast {
        val store = KeyStore.getInstance("JKS")
        posStore.inputStream().use { store.load(it, "android".toCharArray()) }
        val cert = requireNotNull(store.getCertificate("androiddebugkey"))
        val fingerprint = MessageDigest.getInstance("SHA-256").digest(cert.encoded)
            .joinToString("") { "%02x".format(it) }
        check(fingerprint == "98bd6643b0121e9c7d20be4c19b0fd1a314a8ad75ea3f6ab9781699bbe1f8d70") {
            "Unexpected NayRoy POS signing key. Restore the original 98BD keystore."
        }
    }
}
if (!posTrial) {
    tasks.matching { it.name == "preReleaseBuild" }.configureEach {
        dependsOn(checkPosSigningKey)
    }
}

android {
    if (!posTrial) signingConfigs.getByName("debug").storeFile = posStore
    namespace = "com.example.nayroy_pos"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.nayroy_pos"
        val trial = posTrial
        if (trial) applicationIdSuffix = ".lantrial"
        manifestPlaceholders["posLabel"] = if (trial) "NayRoy WiFi TEST" else "NayRoy POS"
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
    }

    buildTypes {
        release {
            proguardFiles("proguard-rules.pro")
            // TODO: Add your own signing config for the release build.
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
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