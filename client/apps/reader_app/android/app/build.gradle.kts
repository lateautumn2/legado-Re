import java.time.LocalDate
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val signingProperties = Properties().apply {
    val propertiesFile = rootProject.file("key.properties")
    if (propertiesFile.isFile) propertiesFile.inputStream().use { load(it) }
}

fun releaseSecret(envName: String, propertyName: String): String? =
    providers.environmentVariable(envName).orNull?.takeIf { it.isNotBlank() }
        ?: signingProperties.getProperty(propertyName)?.takeIf { it.isNotBlank() }

val reKeyStore = releaseSecret("READING_RE_ANDROID_KEYSTORE", "storeFile")
    ?.let { rootProject.file(it) }
val reStorePassword = releaseSecret("READING_RE_ANDROID_STORE_PASSWORD", "storePassword")
val reKeyAlias = releaseSecret("READING_RE_ANDROID_KEY_ALIAS", "keyAlias") ?: "reading-re"
val reKeyPassword = releaseSecret("READING_RE_ANDROID_KEY_PASSWORD", "keyPassword")
val hasReleaseKey =
    reKeyStore?.isFile == true && reStorePassword != null && reKeyPassword != null

// Dart pubspec disallows a leading zero in the patch component. Restore the
// six-digit MMDDNN field for Android's installed versionName.
val reVersion = Regex("""([1-9][0-9]*)\.([0-9]{1,2})\.([0-9]{1,6})""")
    .matchEntire(flutter.versionName)
val reYear = reVersion?.groupValues?.get(2)?.padStart(2, '0')
val reDate = reVersion?.groupValues?.get(3)?.padStart(6, '0')
val reVersionName = if (reVersion == null) flutter.versionName
    else "${reVersion.groupValues[1]}.$reYear.$reDate"
val reVersionCode = flutter.versionCode

android {
    namespace = "io.legado.reader_app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Keep the existing Re ID for updates; the legacy reader uses io.legado.app.
        applicationId = "io.legado.reader_app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = reVersionName
    }

    signingConfigs {
        if (hasReleaseKey) {
            create("readingReRelease") {
                storeFile = reKeyStore
                storePassword = reStorePassword
                keyAlias = reKeyAlias
                keyPassword = reKeyPassword
            }
        }
    }

    buildTypes {
        debug {
            applicationIdSuffix = ".debug"
        }
        release {
            if (hasReleaseKey) signingConfig = signingConfigs.getByName("readingReRelease")
        }
    }
}

val verifyReadingReRelease = tasks.register("verifyReadingReRelease") {
    doLast {
        check(hasReleaseKey) {
            "Reading Re release needs its own keystore. Configure android/key.properties " +
                "or READING_RE_ANDROID_* variables; debug signing is not accepted."
        }
        check(reYear != null && reDate != null) {
            "Reading Re version must use major.YY.MMDDNN."
        }
        check(reDate.substring(4).toInt() > 0) { "Release sequence must be 01–99." }
        LocalDate.of(
            2000 + reYear.toInt(),
            reDate.substring(0, 2).toInt(),
            reDate.substring(2, 4).toInt(),
        )
        check(reVersionCode == "$reYear$reDate".toInt()) {
            "Reading Re Android versionCode must be YYMMDDNN and match versionName."
        }
    }
}
tasks.matching { it.name == "preReleaseBuild" }.configureEach {
    dependsOn(verifyReadingReRelease)
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
