import groovy.json.JsonSlurper

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

fun truthy(value: String?): Boolean =
    when (value?.trim()?.lowercase()) {
        "1", "true", "yes", "on" -> true
        else -> false
    }

fun csvValues(value: String): List<String> =
    value.split(",")
        .map { it.trim() }
        .filter { it.isNotEmpty() }

fun androidAbisFromFlutterTargets(value: String): List<String> =
    csvValues(value).mapNotNull {
        when (it) {
            "android-arm" -> "armeabi-v7a"
            "android-arm64" -> "arm64-v8a"
            "android-x64" -> "x86_64"
            else -> null
        }
    }

val allAqliEdgeAndroidAbis = listOf("armeabi-v7a", "arm64-v8a", "x86", "x86_64")
val aqliEdgeAndroidAbis = providers.gradleProperty("aqliEdgeAndroidAbis")
    .orElse(providers.environmentVariable("AQLI_EDGE_ANDROID_ABIS"))
    .map(::csvValues)
    .orElse(providers.gradleProperty("target-platform").map(::androidAbisFromFlutterTargets))
    .getOrElse(listOf("arm64-v8a"))
val aqliEdgeIncludeVulkanValidationLayer = providers.gradleProperty("aqliEdgeIncludeVulkanValidation")
    .orElse(providers.environmentVariable("AQLI_EDGE_INCLUDE_VULKAN_VALIDATION"))
    .map(::truthy)
    .getOrElse(false)

fun androidDevDependencyPluginNames(): List<String> {
    val metadataFile = rootProject.file("../.flutter-plugins-dependencies")
    if (!metadataFile.isFile) {
        return emptyList()
    }
    val metadata = JsonSlurper().parse(metadataFile) as? Map<*, *> ?: return emptyList()
    val pluginsByPlatform = metadata["plugins"] as? Map<*, *> ?: return emptyList()
    val androidPlugins = pluginsByPlatform["android"] as? List<*> ?: return emptyList()
    return androidPlugins.mapNotNull { plugin ->
        val fields = plugin as? Map<*, *> ?: return@mapNotNull null
        val name = fields["name"] as? String ?: return@mapNotNull null
        if (fields["dev_dependency"] == true) name else null
    }
}

fun stripGeneratedPluginRegistrantBlocks(
    contents: String,
    pluginNames: Iterable<String>
): String {
    var nextContents = contents
    pluginNames.forEach { pluginName ->
        val block = Regex(
            pattern = "\\n    try \\{\\s*" +
                "flutterEngine\\.getPlugins\\(\\)\\.add\\(new [^;]+\\);\\s*" +
                "\\} catch \\(Exception e\\) \\{\\s*" +
                "Log\\.e\\(TAG, \"Error registering plugin ${Regex.escape(pluginName)}, [^\"]+\", e\\);\\s*" +
                "\\}",
            options = setOf(RegexOption.DOT_MATCHES_ALL)
        )
        nextContents = block.replace(nextContents, "")
    }
    return nextContents
}

android {
    namespace = "tech.kayys.aqli_edge_example"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "tech.kayys.aqli_edge_example"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        ndk {
            abiFilters += aqliEdgeAndroidAbis
        }
    }

    packaging {
        jniLibs {
            excludes += allAqliEdgeAndroidAbis
                .filterNot { aqliEdgeAndroidAbis.contains(it) }
                .map { "lib/$it/*.so" }
            if (!aqliEdgeIncludeVulkanValidationLayer) {
                excludes += allAqliEdgeAndroidAbis
                    .map { "lib/$it/libVkLayer_khronos_validation.so" }
            }
        }
    }

    buildTypes {
        release {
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

val stripReleaseDevDependencyPluginRegistrant = tasks.register("stripReleaseDevDependencyPluginRegistrant") {
    group = "build"
    description = "Removes dev-dependency plugin registrations from the generated Android release registrant."
    val metadataFile = rootProject.file("../.flutter-plugins-dependencies")
    val registrantFile = file("src/main/java/io/flutter/plugins/GeneratedPluginRegistrant.java")
    val backupFile = layout.buildDirectory.file("aqli-edge/release/GeneratedPluginRegistrant.java")
    inputs.file(metadataFile).optional()
    inputs.file(registrantFile).optional()
    outputs.file(backupFile)
    outputs.upToDateWhen { false }

    doLast {
        val backup = backupFile.get().asFile
        val devDependencyPlugins = androidDevDependencyPluginNames()
        if (devDependencyPlugins.isEmpty() || !registrantFile.isFile) {
            backup.delete()
            return@doLast
        }

        val original = registrantFile.readText()
        val stripped = stripGeneratedPluginRegistrantBlocks(original, devDependencyPlugins)
        if (stripped != original) {
            backup.parentFile.mkdirs()
            backup.writeText(original)
            registrantFile.writeText(stripped)
            logger.lifecycle(
                "Stripped release-only dev plugin registrations: ${devDependencyPlugins.joinToString()}"
            )
        } else {
            backup.delete()
        }
    }
}

val restoreReleaseDevDependencyPluginRegistrant = tasks.register("restoreReleaseDevDependencyPluginRegistrant") {
    group = "build"
    description = "Restores the generated Android plugin registrant after release compilation."
    val registrantFile = file("src/main/java/io/flutter/plugins/GeneratedPluginRegistrant.java")
    val backupFile = layout.buildDirectory.file("aqli-edge/release/GeneratedPluginRegistrant.java")
    outputs.upToDateWhen { false }
    onlyIf {
        backupFile.get().asFile.isFile
    }

    doLast {
        val backup = backupFile.get().asFile
        registrantFile.writeText(backup.readText())
        backup.delete()
        logger.lifecycle("Restored generated Android plugin registrant after release compilation.")
    }
}

tasks.matching { it.name == "compileReleaseJavaWithJavac" }.configureEach {
    dependsOn(stripReleaseDevDependencyPluginRegistrant)
    finalizedBy(restoreReleaseDevDependencyPluginRegistrant)
}
