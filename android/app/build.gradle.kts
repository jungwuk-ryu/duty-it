import java.util.Properties
import java.io.FileInputStream
import java.util.Base64

plugins {
    id("com.android.application")
    id("com.google.gms.google-services")
    id("org.jetbrains.kotlin.android")
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.firebase.crashlytics")
}

android {
    namespace = "com.dutyit.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = "27.0.12077973"

    val keystoreProperties = Properties()
    val keystorePropertiesFile = rootProject.file("key.properties")
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }
    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }

    defaultConfig {
        applicationId = "com.dutyit.app"
        minSdk = flutter.minSdkVersion 
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            storeFile = file(keystoreProperties["storeFile"] as String)
            storePassword = keystoreProperties["storePassword"] as String
            keyAlias = keystoreProperties["keyAlias"] as String
            keyPassword = keystoreProperties["keyPassword"] as String
        }
    }

    buildTypes {
        getByName("release") {
            signingConfig = signingConfigs.getByName("release")

            isMinifyEnabled = true
            isShrinkResources = true

            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )

            ndk {
                debugSymbolLevel = "FULL"
            }
        }
    }
}

/**
 * Whether a build has the wake-up alarms. A store build leaves them out, with every permission they
 * need, until it is made with `--dart-define=WAKE_ALARMS=true`, by which the Flutter side goes too.
 */
fun hasWakeAlarms(isRelease: Boolean): Boolean =
    (project.findProperty("dart-defines") as String?).orEmpty().split(",").filter(String::isNotEmpty)
        .map { String(Base64.getDecoder().decode(it)) }
        .lastOrNull { it.startsWith("WAKE_ALARMS=") }
        ?.endsWith("=true") ?: !isRelease

androidComponents {
    onVariants { variant ->
        if (hasWakeAlarms(isRelease = variant.buildType == "release")) {
            variant.sources.manifests.addStaticManifestFile("src/wake/AndroidManifest.xml")
        }
    }
}

dependencies {
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20240303") // Android's own is a stub in unit tests.
}

flutter {
    source = "../.."
}
