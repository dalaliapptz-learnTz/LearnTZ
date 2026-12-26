import java.util.Properties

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
            val keyPropsFile = rootProject.file("key.properties")
            val keyProps = Properties()
            if (keyPropsFile.exists()) {
                keyPropsFile.inputStream().use { stream -> keyProps.load(stream) }
            }
            val keystorePath = System.getenv("KEYSTORE_PATH")
                ?: (project.findProperty("LEARNTZ_KEYSTORE_PATH") as String?)
                ?: keyProps.getProperty("storeFile")
            if (!keystorePath.isNullOrBlank() && file(keystorePath).exists()) {
                storeFile = file(keystorePath)
                storePassword = System.getenv("KEYSTORE_PASSWORD")
                    ?: (project.findProperty("LEARNTZ_KEYSTORE_PASSWORD") as String?)
                    ?: keyProps.getProperty("storePassword")
                    ?: ""
                keyAlias = System.getenv("KEY_ALIAS")
                    ?: (project.findProperty("LEARNTZ_KEY_ALIAS") as String?)
                    ?: keyProps.getProperty("keyAlias")
                    ?: ""
                keyPassword = System.getenv("KEY_PASSWORD")
                    ?: (project.findProperty("LEARNTZ_KEY_PASSWORD") as String?)
                    ?: keyProps.getProperty("keyPassword")
                    ?: ""
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }
}

gradle.taskGraph.whenReady {
    val isReleaseBuild = allTasks.any { task ->
        task.name.contains("Release", ignoreCase = true) &&
            (task.name.startsWith("assemble") ||
                task.name.startsWith("bundle") ||
                task.name.startsWith("package") ||
                task.name.startsWith("sign"))
    }
    if (isReleaseBuild) {
        val releaseConfig = android.signingConfigs.getByName("release")
        val missingStore = releaseConfig.storeFile == null || !releaseConfig.storeFile!!.exists()
        val missingCreds = releaseConfig.storePassword.isNullOrBlank() ||
            releaseConfig.keyAlias.isNullOrBlank() ||
            releaseConfig.keyPassword.isNullOrBlank()
        if (missingStore || missingCreds) {
            throw GradleException(
                "Android release signing is not configured. Provide android/key.properties " +
                    "or KEYSTORE_PATH, KEYSTORE_PASSWORD, KEY_ALIAS, and KEY_PASSWORD.",
            )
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
