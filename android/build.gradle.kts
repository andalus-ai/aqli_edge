import java.util.Properties
import org.gradle.api.GradleException

buildscript {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
    dependencies {
        classpath("org.jetbrains.kotlin:kotlin-gradle-plugin:2.2.20")
    }
}

group = "tech.kayys.aqli_edge"
version = "1.0-SNAPSHOT"

allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

plugins {
    id("com.android.library")
}

pluginManager.apply("org.jetbrains.kotlin.android")

fun truthy(value: String?): Boolean =
    when (value?.trim()?.lowercase()) {
        "1", "true", "yes", "on" -> true
        else -> false
    }

fun hasPackagedNativeLibrary(fileName: String): Boolean {
    val jniLibs = file("src/main/jniLibs")
    return jniLibs.exists() && jniLibs.walkTopDown().any { it.isFile && it.name == fileName }
}

fun packagedNativeLibraries(fileName: String): List<File> {
    val jniLibs = file("src/main/jniLibs")
    if (!jniLibs.exists()) {
        return emptyList()
    }
    return jniLibs.walkTopDown()
        .filter { it.isFile && it.name == fileName }
        .toList()
}

fun providerBoolean(name: String, environmentVariable: String): Boolean? {
    val raw = providers.gradleProperty(name)
        .orElse(providers.environmentVariable(environmentVariable))
        .orNull
        ?.trim()
        ?.takeIf { it.isNotEmpty() }
    return raw?.let(::truthy)
}

fun cmakeBoolean(
    projectProperty: String,
    environmentVariable: String,
    defaultValue: Boolean = false
): String {
    val raw = providers.gradleProperty(projectProperty)
        .orElse(providers.environmentVariable(environmentVariable))
        .orNull
    val enabled = if (raw == null) defaultValue else truthy(raw)
    return if (enabled) "ON" else "OFF"
}

val androidNativeLibraryFileName = "libaqli_edge_runtime.so"
val buildSourceRuntime = providerBoolean(
    "aqliEdgeBuildSourceRuntime",
    "AQLI_EDGE_BUILD_SOURCE_RUNTIME"
) ?: false
val usePrebuiltRuntime = !buildSourceRuntime &&
    (providerBoolean(
        "aqliEdgeUsePrebuiltRuntime",
        "AQLI_EDGE_USE_PREBUILT_RUNTIME"
    ) ?: hasPackagedNativeLibrary(androidNativeLibraryFileName))
val enableLiteRtDependency = providerBoolean(
    "aqliEdgeEnableLiteRtRuntime",
    "AQLI_EDGE_ENABLE_LITERT_RUNTIME"
) ?: false
val enableOnnxDependency = providerBoolean(
    "aqliEdgeEnableOnnxRuntime",
    "AQLI_EDGE_ENABLE_ONNX_RUNTIME"
) ?: false

fun flutterSdkRoot(): File? {
    val propertyFiles = listOf(
        file("local.properties"),
        file("../example/android/local.properties")
    )
    for (propertyFile in propertyFiles) {
        if (!propertyFile.isFile) {
            continue
        }
        val properties = Properties()
        propertyFile.inputStream().use { properties.load(it) }
        val path = properties.getProperty("flutter.sdk")?.trim()
        if (!path.isNullOrEmpty()) {
            return file(path)
        }
    }

    return System.getenv("FLUTTER_ROOT")
        ?.trim()
        ?.takeIf { it.isNotEmpty() }
        ?.let { file(it) }
}

val flutterEmbeddingJar = flutterSdkRoot()
    ?.resolve("bin/cache/artifacts/engine/android-arm64/flutter.jar")
    ?.takeIf { it.isFile }

val requiredNativeExportSymbols = listOf(
    "aqli_edge_runtime_version",
    "aqli_edge_runtime_profile_json",
    "aqli_edge_runtime_model_formats_csv",
    "aqli_edge_runtime_mobile_features_csv",
    "aqli_edge_runtime_build_profile",
    "aqli_edge_runtime_delegates_json",
    "aqli_edge_runtime_last_error",
    "aqli_edge_runtime_supports_format",
    "aqli_edge_runtime_supports_feature",
    "aqli_edge_runtime_open_model",
    "aqli_edge_runtime_close_model",
    "aqli_edge_runtime_warm_model",
    "aqli_edge_runtime_probe_model",
    "aqli_edge_runtime_adapter_diagnostics",
    "aqli_edge_runtime_infer",
    "aqli_edge_runtime_infer_with_options",
    "aqli_edge_runtime_run_operation",
    "aqli_edge_runtime_infer_text",
    "Java_tech_kayys_aqli_1edge_AqliEdgePlugin_nativeRuntimeVersion",
    "Java_tech_kayys_aqli_1edge_AqliEdgePlugin_nativeRuntimeProfileJson",
    "Java_tech_kayys_aqli_1edge_AqliEdgePlugin_nativeRuntimeDelegatesJson",
    "Java_tech_kayys_aqli_1edge_AqliEdgePlugin_nativeRuntimeBuildProfile",
    "Java_tech_kayys_aqli_1edge_AqliEdgePlugin_nativeLastStatus",
    "Java_tech_kayys_aqli_1edge_AqliEdgePlugin_nativeLastError",
    "Java_tech_kayys_aqli_1edge_AqliEdgePlugin_nativeCloseModelCache",
    "Java_tech_kayys_aqli_1edge_AqliEdgePlugin_nativeWarmModel",
    "Java_tech_kayys_aqli_1edge_AqliEdgePlugin_nativeProbeModel",
    "Java_tech_kayys_aqli_1edge_AqliEdgePlugin_nativeAdapterDiagnostics",
    "Java_tech_kayys_aqli_1edge_AqliEdgePlugin_nativeRunOperation",
    "Java_tech_kayys_aqli_1edge_AqliEdgePlugin_nativeRunText"
)

fun androidSdkRoot(): File? {
    val propertyFiles = listOf(
        file("local.properties"),
        file("../example/android/local.properties")
    )
    for (propertyFile in propertyFiles) {
        if (!propertyFile.isFile) {
            continue
        }
        val properties = Properties()
        propertyFile.inputStream().use { properties.load(it) }
        val path = properties.getProperty("sdk.dir")?.trim()
        if (!path.isNullOrEmpty()) {
            return file(path)
        }
    }

    return (System.getenv("ANDROID_HOME") ?: System.getenv("ANDROID_SDK_ROOT"))
        ?.trim()
        ?.takeIf { it.isNotEmpty() }
        ?.let { file(it) }
}

fun ndkHostTag(): String {
    val osName = System.getProperty("os.name").lowercase()
    return when {
        osName.contains("mac") -> "darwin-x86_64"
        osName.contains("linux") -> "linux-x86_64"
        osName.contains("windows") -> "windows-x86_64"
        else -> throw GradleException("Unsupported host OS for Android NDK llvm-nm: $osName")
    }
}

fun llvmNmExecutable(): File {
    val sdkRoot = androidSdkRoot()
        ?: throw GradleException("Android SDK not found; set sdk.dir, ANDROID_HOME, or ANDROID_SDK_ROOT")
    val ndkRoot = sdkRoot.resolve("ndk")
    val hostTag = ndkHostTag()
    val versions = ndkRoot.listFiles()
        ?.filter { it.isDirectory }
        ?.sortedByDescending { it.name }
        ?: emptyList()
    for (version in versions) {
        val candidate = version.resolve("toolchains/llvm/prebuilt/$hostTag/bin/llvm-nm")
        if (candidate.isFile) {
            return candidate
        }
    }
    throw GradleException("Android NDK llvm-nm not found under ${ndkRoot.absolutePath}")
}

android {
    namespace = "tech.kayys.aqli_edge"

    compileSdk = 36

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    sourceSets {
        getByName("main") {
            java.srcDirs("src/main/kotlin")
        }
        getByName("test") {
            java.srcDirs("src/test/kotlin")
        }
    }

    defaultConfig {
        minSdk = 24
        if (!usePrebuiltRuntime) {
            externalNativeBuild {
                cmake {
                    cppFlags += listOf("-std=c++17")
                    arguments += listOf(
                        "-DAQLI_EDGE_ENABLE_LITERT_RUNTIME=${cmakeBoolean("aqliEdgeEnableLiteRtRuntime", "AQLI_EDGE_ENABLE_LITERT_RUNTIME", hasPackagedNativeLibrary("libLiteRt.so"))}",
                        "-DAQLI_EDGE_ENABLE_LITERT_TEXT_GENERATION=${cmakeBoolean("aqliEdgeEnableLiteRtTextGeneration", "AQLI_EDGE_ENABLE_LITERT_TEXT_GENERATION")}",
                        "-DAQLI_EDGE_ENABLE_ONNX_RUNTIME=${cmakeBoolean("aqliEdgeEnableOnnxRuntime", "AQLI_EDGE_ENABLE_ONNX_RUNTIME", hasPackagedNativeLibrary("libonnxruntime.so"))}",
                        "-DAQLI_EDGE_ENABLE_ONNX_TEXT_GENERATION=${cmakeBoolean("aqliEdgeEnableOnnxTextGeneration", "AQLI_EDGE_ENABLE_ONNX_TEXT_GENERATION")}"
                    )
                }
            }
        }
    }

    if (!usePrebuiltRuntime) {
        externalNativeBuild {
            cmake {
                path = file("src/main/cpp/CMakeLists.txt")
                version = "3.22.1"
            }
        }
    }

    testOptions {
        unitTests {
            isIncludeAndroidResources = true
            all {
                it.useJUnitPlatform()

                it.outputs.upToDateWhen { false }

                it.testLogging {
                    events("passed", "skipped", "failed", "standardOut", "standardError")
                    showStandardStreams = true
                }
            }
        }
    }
}

extensions.configure<org.jetbrains.kotlin.gradle.dsl.KotlinAndroidProjectExtension>("kotlin") {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
    }
}

dependencies {
    flutterEmbeddingJar?.let {
        compileOnly(files(it))
        testImplementation(files(it))
    }
    testImplementation("org.jetbrains.kotlin:kotlin-test")
    testImplementation("org.mockito:mockito-core:5.0.0")

    // Runtime AARs are opt-in to keep the default plugin footprint small.
    // These dependencies package their native libraries into consuming apps;
    // they do not by themselves prove that an operation adapter is runnable.
    if (enableLiteRtDependency) {
        implementation(libs.litert.android)
    }
    if (enableOnnxDependency) {
        implementation(libs.onnxruntime.android)
    }
}

val verifyDebugNativeExports = tasks.register("verifyDebugNativeExports") {
    group = "verification"
    description = "Verifies Android Aqli Edge runtime and JNI exports."
    if (!usePrebuiltRuntime) {
        dependsOn("externalNativeBuildDebug")
    }

    doLast {
        logger.lifecycle(
            "Aqli Edge Android native mode: ${if (usePrebuiltRuntime) "prebuilt jniLibs" else "source CMake build"}"
        )
        val nativeLibraries = if (usePrebuiltRuntime) {
            packagedNativeLibraries(androidNativeLibraryFileName)
        } else {
            val cxxDir = layout.buildDirectory.dir("intermediates/cxx/Debug").get().asFile
            if (cxxDir.isDirectory) {
                cxxDir.walkTopDown()
                    .filter { it.isFile && it.name == androidNativeLibraryFileName }
                    .filter { it.path.contains("${File.separator}obj${File.separator}") }
                    .toList()
            } else {
                emptyList()
            }
        }
        if (nativeLibraries.isEmpty()) {
            val source = if (usePrebuiltRuntime) {
                file("src/main/jniLibs").absolutePath
            } else {
                layout.buildDirectory.dir("intermediates/cxx/Debug").get().asFile.absolutePath
            }
            throw GradleException("No Android $androidNativeLibraryFileName was found under $source")
        }

        val llvmNm = llvmNmExecutable()
        nativeLibraries.forEach { library ->
            val process = ProcessBuilder(
                llvmNm.absolutePath,
                "-D",
                "--defined-only",
                library.absolutePath
            ).redirectErrorStream(true).start()
            val output = process.inputStream.bufferedReader().use { it.readText() }
            val exitCode = process.waitFor()
            if (exitCode != 0) {
                throw GradleException(
                    "Failed to inspect Android native exports for ${library.absolutePath}:\n$output"
                )
            }
            val missing = requiredNativeExportSymbols.filterNot { output.contains(it) }
            if (missing.isNotEmpty()) {
                throw GradleException(
                    "Android native library ${library.absolutePath} is missing exports:\n" +
                        missing.joinToString(separator = "\n") { " - $it" }
                )
            }
        }

        logger.lifecycle(
            "Verified Android Aqli Edge exports: ${requiredNativeExportSymbols.size} symbols in ${nativeLibraries.size} ${if (usePrebuiltRuntime) "prebuilt" else "source-built"} ABI library/libraries"
        )
    }
}

tasks.matching { it.name == "testDebugUnitTest" }.configureEach {
    dependsOn(verifyDebugNativeExports)
}
