import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// FCM push needs the Firebase config of Valid Code's Firebase project.
// It is not committed: put it at android/app/google-services.json (see README).
// Without it the app still builds and works, but cannot ring while closed.
val googleServicesJson = file("google-services.json")
if (googleServicesJson.exists()) {
    println("google-services.json found: FCM push enabled")
    apply(plugin = "com.google.gms.google-services")
} else {
    println("google-services.json not found: FCM push disabled")
}

// Release signing (upload key for Google Play). android/key.properties is not
// committed; without it release builds are signed with the debug key.
val keystoreProperties = Properties().apply {
    val f = rootProject.file("key.properties")
    if (f.exists()) f.inputStream().use { load(it) }
}

android {
    namespace = "jp.validcode.validphone"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "jp.validcode.validphone"
        // Android 9+, same as the Linphone Android app.
        minSdk = 28
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        ndk {
            // Real devices (ARM), same as the Linphone Android app.
            abiFilters += listOf("armeabi-v7a", "arm64-v8a")
        }
    }

    signingConfigs {
        if (keystoreProperties.getProperty("storeFile") != null) {
            create("release") {
                storeFile = rootProject.file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
            // R8 shrinks and obfuscates the app code (Google Play warns when
            // it is off). Linphone is called from native code over JNI, so
            // its classes are kept as they are: see proguard-rules.pro.
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    // Same SDK line as iOS (5.5). Android patch numbers differ from iOS ones,
    // so take the newest 5.5.x published on download.linphone.org (as the
    // Linphone Android app does).
    implementation("org.linphone:linphone-sdk-android:5.5.+")
    implementation("androidx.core:core-ktx:1.16.0")
    // FCM. Linphone's own FirebaseMessaging service picks the token up.
    implementation(platform("com.google.firebase:firebase-bom:35.1.0"))
    implementation("com.google.firebase:firebase-messaging")
}

flutter {
    source = "../.."
}
