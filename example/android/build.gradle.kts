allprojects {
    repositories {
        google()
        mavenCentral()
    }

    configurations.configureEach {
        resolutionStrategy.eachDependency {
            if (
                requested.group == "androidx.test" &&
                requested.name == "runner" &&
                requested.version?.endsWith("+") == true
            ) {
                useVersion("1.2.0")
                because("Flutter integration_test declares androidx.test:runner dynamically; pin it so offline edge builds are reproducible.")
            }
        }
    }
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

val aqliEdgeAndroidAbis = providers.gradleProperty("aqliEdgeAndroidAbis")
    .orElse(providers.environmentVariable("AQLI_EDGE_ANDROID_ABIS"))
    .map(::csvValues)
    .orElse(providers.gradleProperty("target-platform").map(::androidAbisFromFlutterTargets))
    .getOrElse(listOf("arm64-v8a"))
val aqliEdgeDebugApkMaxBytes = providers.gradleProperty("aqliEdgeDebugApkMaxBytes")
    .orElse(providers.environmentVariable("AQLI_EDGE_DEBUG_APK_MAX_BYTES"))
    .map { it.toLong() }
    .getOrElse(96L * 1024L * 1024L)
val aqliEdgeReleaseApkMaxBytes = providers.gradleProperty("aqliEdgeReleaseApkMaxBytes")
    .orElse(providers.environmentVariable("AQLI_EDGE_RELEASE_APK_MAX_BYTES"))
    .map { it.toLong() }
    .getOrElse(48L * 1024L * 1024L)
val forbiddenEmbeddedModelExtensions = listOf(
    ".ckpt",
    ".gguf",
    ".litert",
    ".litertlm",
    ".mlmodel",
    ".mlpackage",
    ".onnx",
    ".ort",
    ".pb",
    ".pth",
    ".pt",
    ".safetensors",
    ".task",
    ".tflite"
)

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}

data class AqliEdgeApkEntry(
    val name: String,
    val size: Long
)

fun isForbiddenEmbeddedModelEntry(name: String): Boolean {
    val lowerName = name.lowercase()
    return forbiddenEmbeddedModelExtensions.any { extension ->
        lowerName.endsWith(extension) || lowerName.contains("$extension/")
    }
}

fun registerAqliEdgeApkVerifier(
    buildType: String,
    maxBytes: Long
) {
    val capitalizedBuildType = buildType.substring(0, 1).uppercase() + buildType.substring(1)
    tasks.register("verifyAqliEdge${capitalizedBuildType}Apk") {
        group = "verification"
        description = "Builds the Android example $buildType APK and verifies the packaged Aqli Edge native bridge."
        dependsOn(":app:assemble$capitalizedBuildType")

        doLast {
            val apk = rootProject.layout.buildDirectory
                .file("app/outputs/flutter-apk/app-$buildType.apk")
                .get()
                .asFile
            require(apk.isFile) {
                "${capitalizedBuildType} APK was not found at ${apk.absolutePath}"
            }

            java.util.zip.ZipFile(apk).use { zip ->
                val apkEntries = zip.entries().asSequence()
                    .map { AqliEdgeApkEntry(it.name, it.size) }
                    .toList()
                val nativeEntries = apkEntries
                    .map { it.name }
                    .filter { it.startsWith("lib/") && it.endsWith(".so") }
                    .toList()
                val bridgeEntries = nativeEntries
                    .filter { it.endsWith("/libaqli_edge_runtime.so") }
                require(bridgeEntries.isNotEmpty()) {
                    "${capitalizedBuildType} APK does not include libaqli_edge_runtime.so"
                }

                val unexpectedAbiEntries = nativeEntries
                    .filterNot { entry ->
                        aqliEdgeAndroidAbis.any { abi -> entry.startsWith("lib/$abi/") }
                    }
                require(unexpectedAbiEntries.isEmpty()) {
                    "${capitalizedBuildType} APK includes native libraries outside ${aqliEdgeAndroidAbis.joinToString()}: ${unexpectedAbiEntries.joinToString()}"
                }

                require(apk.length() <= maxBytes) {
                    "${capitalizedBuildType} APK is ${apk.length() / 1024} KiB, which exceeds the Aqli Edge budget of ${maxBytes / 1024} KiB"
                }

                val embeddedModelEntries = apkEntries
                    .filter { isForbiddenEmbeddedModelEntry(it.name) }
                require(embeddedModelEntries.isEmpty()) {
                    "${capitalizedBuildType} APK includes embedded model payloads; edge models should be selected or downloaded outside the app bundle: " +
                        embeddedModelEntries.joinToString { "${it.name} (${it.size / 1024} KiB)" }
                }

                logger.lifecycle(
                    "Verified Aqli Edge $buildType APK: ${apk.length() / 1024} KiB, ABIs: ${aqliEdgeAndroidAbis.joinToString()}, bridge entries: ${bridgeEntries.joinToString()}"
                )
            }
        }
    }
}

registerAqliEdgeApkVerifier("debug", aqliEdgeDebugApkMaxBytes)
registerAqliEdgeApkVerifier("release", aqliEdgeReleaseApkMaxBytes)
