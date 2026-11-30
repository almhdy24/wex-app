import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
}

// Release signing is REQUIRED and comes from android/key.properties, which CI writes from secrets
// (docs/RELEASE.md):
//   storeFile=upload-keystore.jks   (relative to android/app)   storePassword=  keyAlias=  keyPassword=
// There is no fallback signing: a release task with a missing or incomplete key setup fails the
// build, and debug / profile artifacts are refused outright (owner rule: never ship or produce a
// debug or unsigned build).
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
}

fun signingProblem(): String? {
    if (!keystorePropertiesFile.exists()) {
        return "android/key.properties is missing"
    }
    val empty = listOf("storeFile", "storePassword", "keyAlias", "keyPassword")
        .filter { keystoreProperties.getProperty(it).isNullOrBlank() }
    if (empty.isNotEmpty()) {
        return "android/key.properties has empty or missing values: " + empty.joinToString(", ")
    }
    val store = file(keystoreProperties.getProperty("storeFile"))
    if (!store.isFile) {
        return "the keystore file " + store.path + " does not exist"
    }
    return null
}

val releaseSigningProblem: String? = signingProblem()

gradle.taskGraph.whenReady {
    val names = allTasks.map { it.name }
    val debugLike = names.filter { Regex("^(assemble|bundle|package|install)(Debug|Profile)").containsMatchIn(it) }
    if (debugLike.isNotEmpty()) {
        throw GradleException(
            "Debug and profile builds are not allowed in this project (" + debugLike.first() +
                "). Only signed release builds: flutter build appbundle --release / flutter build apk --release (CI)."
        )
    }
    val releaseBuild = names.any { Regex("^(assemble|bundle|package|sign)Release").containsMatchIn(it) }
    if (releaseBuild && releaseSigningProblem != null) {
        throw GradleException(
            "Release signing is not configured: " + releaseSigningProblem +
                ". Provide the upload keystore (CI writes it from the ANDROID_KEYSTORE_* secrets, see docs/RELEASE.md). " +
                "There is no debug or unsigned fallback."
        )
    }
}

android {
    namespace = "com.wextechnology.wex_app"
    // Google Play requires targetSdk 36 (Android 16). Flutter 3.47.9 already defaults to 36 for
    // both; they are pinned here so a Flutter upgrade can never lower them silently.
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.wextechnology.wex_app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = maxOf(flutter.minSdkVersion, 23)  // firebase_messaging requires 23+ (Flutter 3.47.9: 24)
        targetSdk = 36
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            if (releaseSigningProblem == null) {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    // Native libraries stay uncompressed and page-aligned inside the APK/AAB (no extractNativeLibs):
    // required for 16 KB page-size devices. Alignment of the plugins' own .so files is checked in
    // CI (zipalign -P 16).
    packaging {
        jniLibs {
            useLegacyPackaging = false
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
            isDebuggable = false
            // R8 + resource shrinking. The Flutter Gradle plugin also enables both and adds
            // proguard-rules.pro automatically; stated here so it is explicit and reviewable.
            isMinifyEnabled = true
            isShrinkResources = true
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
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.3")
}
