import org.jetbrains.kotlin.gradle.dsl.JvmTarget
import java.util.Properties

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("org.jetbrains.kotlin.plugin.compose")
    id("org.jetbrains.kotlin.plugin.serialization")
}

val localProperties = Properties().apply {
    val localPropertiesFile = rootProject.file("local.properties")
    if (localPropertiesFile.isFile) {
        localPropertiesFile.inputStream().use(::load)
    }
}
val geminiTestKey = localProperties.getProperty("geminiTestKey", "")
val includeGeminiTestKey = providers.gradleProperty("includeGeminiTestKey")
    .orNull
    ?.toBooleanStrictOrNull()
    ?: false
val embeddedGeminiTestKey = if (includeGeminiTestKey) geminiTestKey else ""
val isolatedMotionQaApp = providers.gradleProperty("isolatedMotionQaApp")
    .orNull
    ?.toBooleanStrictOrNull()
    ?: false
val rewriteMotionStyleProperty = providers.gradleProperty("rewriteMotionStyle")
val rewriteMotionStyle = rewriteMotionStyleProperty
    .getOrElse("ripple")
val rewriteMotionStyles = setOf("pencil", "ripple", "paper")
if (rewriteMotionStyle !in rewriteMotionStyles) {
    throw GradleException(
        "rewriteMotionStyle must be one of ${rewriteMotionStyles.sorted().joinToString()}, got '$rewriteMotionStyle'"
    )
}
// Optional OAuth web client id for the Drive appData integration. If absent, the
// Android installed-app flow proceeds without a server client id (which is fine for
// device-only sync). Set in android/local.properties as: driveOauthClientId=<value>
val driveOauthClientId = localProperties.getProperty("driveOauthClientId", "")
fun buildConfigString(value: String): String = "\"${value.replace("\\", "\\\\").replace("\"", "\\\"")}\""

val keystoreProperties = Properties().apply {
    val keystorePropertiesFile = rootProject.file("keystore.properties")
    if (keystorePropertiesFile.isFile) {
        keystorePropertiesFile.inputStream().use(::load)
    }
}

fun Properties.nonBlankProperty(name: String): String? =
    getProperty(name)?.takeIf { it.isNotBlank() }

fun env(name: String): String? =
    System.getenv(name)?.takeIf { it.isNotBlank() }

fun Map<String, String?>.completeSigningProperties(): Map<String, String>? =
    takeIf { values.all { value -> value.isNullOrBlank().not() } }?.mapValues { it.value.orEmpty() }

val environmentSigningProperties = mapOf(
    "storeFile" to env("RHYMEAI_KEYSTORE_FILE"),
    "storePassword" to env("RHYMEAI_STORE_PASSWORD"),
    "keyAlias" to env("RHYMEAI_KEY_ALIAS"),
    "keyPassword" to env("RHYMEAI_KEY_PASSWORD"),
)
val fileSigningProperties = mapOf(
    "storeFile" to keystoreProperties.nonBlankProperty("storeFile"),
    "storePassword" to keystoreProperties.nonBlankProperty("storePassword"),
    "keyAlias" to keystoreProperties.nonBlankProperty("keyAlias"),
    "keyPassword" to keystoreProperties.nonBlankProperty("keyPassword"),
)
val releaseSigningProperties = if (environmentSigningProperties.values.any { it != null }) {
    environmentSigningProperties.completeSigningProperties()
} else {
    fileSigningProperties.completeSigningProperties()
}
val releaseStoreFile = releaseSigningProperties?.get("storeFile")?.let { rootProject.file(it) }
val hasReleaseSigningConfig = releaseSigningProperties != null && releaseStoreFile?.isFile == true
if (!hasReleaseSigningConfig) {
    val appTaskPath = "${project.path}:"
    // Resolved tasks include CLI abbreviations and aggregate dependencies; this runs before any task executes.
    gradle.taskGraph.whenReady(org.gradle.api.Action<org.gradle.api.execution.TaskExecutionGraph> {
        val releaseArtifactRequested = allTasks.any { task ->
            task.path.startsWith(appTaskPath) && (
                task.name == "assembleRelease" ||
                    task.name == "bundleRelease" ||
                    task.name == "validateSigningRelease" ||
                    task.name.startsWith("packageRelease") ||
                    task.name.startsWith("signRelease")
                )
        }
        if (releaseArtifactRequested) {
            throw GradleException(
                "Release signing material missing: configure android/keystore.properties or RHYMEAI_* signing variables"
            )
        }
    })
}

android {
    namespace = "com.rhymeai.app"
    compileSdk {
        version = release(37) {
            minorApiLevel = 2
        }
    }

    defaultConfig {
        applicationId = "com.rhymeai.app"
        minSdk = 26
        targetSdk = 35
        versionCode = 5
        versionName = "1.0"

        ndk {
            abiFilters += setOf("arm64-v8a", "x86_64")
        }

        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        buildConfigField("boolean", "BENCHMARK", "false")
        buildConfigField("String", "REWRITE_MOTION_STYLE", buildConfigString(rewriteMotionStyle))
        buildConfigField(
            "boolean",
            "REWRITE_MOTION_STYLE_IS_OVERRIDE",
            rewriteMotionStyleProperty.isPresent.toString()
        )
    }

    buildFeatures {
        compose = true
        buildConfig = true
    }

    if (hasReleaseSigningConfig) {
        val signingValues = requireNotNull(releaseSigningProperties)
        val signingStoreFile = requireNotNull(releaseStoreFile)
        signingConfigs {
            create("release") {
                storeFile = signingStoreFile
                storePassword = signingValues.getValue("storePassword")
                keyAlias = signingValues.getValue("keyAlias")
                keyPassword = signingValues.getValue("keyPassword")
            }
        }
    }

    buildTypes {
        debug {
            if (isolatedMotionQaApp) applicationIdSuffix = ".motionqa"
            versionNameSuffix = "-$rewriteMotionStyle"
            buildConfigField("String", "GEMINI_TEST_KEY", buildConfigString(embeddedGeminiTestKey))
            buildConfigField("String", "DRIVE_OAUTH_CLIENT_ID", buildConfigString(driveOauthClientId))
        }
        release {
            isMinifyEnabled = true
            if (rewriteMotionStyleProperty.isPresent) {
                versionNameSuffix = "-$rewriteMotionStyle-eval"
            }
            if (hasReleaseSigningConfig) {
                signingConfig = signingConfigs.getByName("release")
            }
            buildConfigField("String", "GEMINI_TEST_KEY", buildConfigString(""))
            buildConfigField("String", "DRIVE_OAUTH_CLIENT_ID", buildConfigString(driveOauthClientId))
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
        create("benchmark") {
            initWith(getByName("release"))
            matchingFallbacks += listOf("release")
            signingConfig = signingConfigs.getByName("debug")
            // Benchmarks on a device that has the owner's com.rhymeai.app measure a separate copy.
            if (isolatedMotionQaApp) applicationIdSuffix = ".motionqa"
            buildConfigField("boolean", "BENCHMARK", "true")
        }
    }

    sourceSets {
        getByName("main") {
            assets.srcDir("../../shared/pronunciation")
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlin {
        compilerOptions {
            jvmTarget.set(JvmTarget.JVM_17)
        }
    }
}

dependencies {
    val composeBom = platform(libs.androidx.compose.bom)
    implementation(composeBom)

    implementation(libs.androidx.core.ktx)
    implementation(libs.androidx.core.splashscreen)
    implementation(libs.androidx.activity.compose)

    implementation(libs.androidx.compose.ui)
    implementation(libs.androidx.compose.ui.tooling.preview)
    implementation(libs.androidx.compose.material3)
    implementation(libs.androidx.compose.material.icons.extended)
    debugImplementation(libs.androidx.compose.ui.tooling)

    implementation(libs.androidx.navigation.compose)

    implementation(libs.androidx.lifecycle.runtime.compose)
    implementation(libs.androidx.lifecycle.viewmodel.compose)
    implementation(libs.androidx.profileinstaller)

    implementation(libs.androidx.datastore.preferences)
    implementation(libs.androidx.glance.appwidget)
    implementation(libs.androidx.security.crypto)

    implementation(libs.generativeai)

    // On-device LLM inference (GGUF support via llama.cpp)
    implementation(project(":kotlinllamacpp"))

    // OAuth for Drive appData scope; Drive REST calls use HttpURLConnection (same
    // idiom as AIService) — no heavy Google API client library needed.
    implementation(libs.play.services.auth)

    implementation(libs.kotlinx.serialization.json)
    implementation(libs.kotlinx.coroutines.android)

    testImplementation(kotlin("test"))
    testImplementation(libs.kotlinx.coroutines.test)

    androidTestImplementation(composeBom)
    androidTestImplementation(libs.androidx.compose.ui.test.junit4)
    androidTestImplementation(libs.androidx.espresso.core)
    androidTestImplementation(libs.androidx.core)
    androidTestImplementation(libs.androidx.junit)
    androidTestImplementation(libs.androidx.runner)
    debugImplementation(libs.androidx.compose.ui.test.manifest)
}
