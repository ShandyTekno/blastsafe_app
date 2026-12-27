import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val hasReleaseKeystore = keystorePropertiesFile.exists()
if (hasReleaseKeystore) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}

android {
    namespace = "com.group.blastsafe"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    defaultConfig {
        applicationId = "com.group.blastsafe"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = "17"
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                val storeFilePath = keystoreProperties.getProperty("storeFile")
                    ?: throw GradleException("key.properties wajib memiliki storeFile")
                storeFile = file(storeFilePath)
                storePassword = keystoreProperties.getProperty("storePassword")
                    ?: throw GradleException("key.properties wajib memiliki storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                    ?: throw GradleException("key.properties wajib memiliki keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                    ?: throw GradleException("key.properties wajib memiliki keyPassword")
            }
        }
    }

    buildTypes {
        release {
            if (hasReleaseKeystore) {
                signingConfig = signingConfigs.getByName("release")
            }
        }
    }
}

gradle.taskGraph.whenReady {
    val isReleaseTask = allTasks.any {
        it.name.contains("Release", ignoreCase = false) &&
            (it.name.startsWith("assemble") || it.name.startsWith("bundle") || it.name.startsWith("package"))
    }
    if (isReleaseTask && !hasReleaseKeystore) {
        throw GradleException(
            "Release build diblokir: android/key.properties belum ditemukan. " +
                "Buat release keystore lokal dan salin template android/key.properties.example ke android/key.properties."
        )
    }
}

// Pastikan aset demo_11d hanya tersedia di build debug/test dan tidak ikut terkemas di APK release.
afterEvaluate {
    tasks.matching {
        it.name.contains("copyFlutterAssetsRelease") ||
            it.name.contains("mergeReleaseAssets")
    }.configureEach {
        doLast {
            val releaseAssetsDir = layout.buildDirectory.dir("intermediates/assets/release").get().asFile
            if (releaseAssetsDir.exists()) {
                releaseAssetsDir.walkTopDown()
                    .filter { it.isDirectory && it.name == "demo_11d" }
                    .forEach { it.deleteRecursively() }
            }
            val flutterAssetsRelease = layout.buildDirectory.dir("intermediates/flutter/release/flutter_assets/assets/demo_11d").get().asFile
            if (flutterAssetsRelease.exists()) {
                flutterAssetsRelease.deleteRecursively()
            }
        }
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.0.4")
}

flutter {
    source = "../.."
}
