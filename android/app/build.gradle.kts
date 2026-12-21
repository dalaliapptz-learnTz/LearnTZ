plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.learntz.learntz"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.learntz.learntz"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    flavorDimensions += listOf("country")
    productFlavors {
        create("tz") {
            dimension = "country"
            // Preserves canonical Play Store package ID for LearnTZ
        }
        create("ke") {
            dimension = "country"
            applicationIdSuffix = ".ke"
        }
        create("ug") {
            dimension = "country"
            applicationIdSuffix = ".ug"
        }
        create("rw") {
            dimension = "country"
            applicationIdSuffix = ".rw"
        }
        create("bi") {
            dimension = "country"
            applicationIdSuffix = ".bi"
        }
        create("ss") {
            dimension = "country"
            applicationIdSuffix = ".ss"
        }
    }

    signingConfigs {
        create("release") {
            val keystorePath = System.getenv("KEYSTORE_PATH") ?: (project.findProperty("LEARNTZ_KEYSTORE_PATH") as String?)
            if (keystorePath != null && file(keystorePath).exists()) {
                storeFile = file(keystorePath)
                storePassword = System.getenv("KEYSTORE_PASSWORD") ?: ((project.findProperty("LEARNTZ_KEYSTORE_PASSWORD") as String?) ?: "")
                keyAlias = System.getenv("KEY_ALIAS") ?: ((project.findProperty("LEARNTZ_KEY_ALIAS") as String?) ?: "learntz")
                keyPassword = System.getenv("KEY_PASSWORD") ?: ((project.findProperty("LEARNTZ_KEY_PASSWORD") as String?) ?: "")
            }
        }
    }

    buildTypes {
        release {
            val releaseConfig = signingConfigs.getByName("release")
            signingConfig = if (releaseConfig.storeFile != null && releaseConfig.storeFile!!.exists()) {
                releaseConfig
            } else {
                signingConfigs.getByName("debug")
            }
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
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
