import com.android.build.gradle.LibraryExtension
import com.android.build.gradle.AppExtension
import org.gradle.api.Project
import org.gradle.api.plugins.ExtensionAware
import org.gradle.api.Action
import java.io.File
import org.gradle.api.initialization.Settings

allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: File = rootProject.layout.buildDirectory.dir("../../build").get().asFile
rootProject.layout.buildDirectory.set(newBuildDir)

subprojects {
    val newSubprojectBuildDir: File = File(newBuildDir, project.name)
    project.layout.buildDirectory.set(newSubprojectBuildDir)

    afterEvaluate {
        if (project.plugins.hasPlugin("com.android.application")) {
            val androidExtension = project.extensions.getByName("android") as AppExtension
            androidExtension.apply {
                compileSdkVersion(36)
                buildToolsVersion("36.0.0")
                if (namespace == null) {
                    namespace = project.group.toString()
                }
                defaultConfig {
                    externalNativeBuild {
                        cmake {
                            arguments.add("-DCMAKE_SHARED_LINKER_FLAGS=-Wl,-z,max-page-size=16384")
                        }
                        ndkBuild {
                            arguments.add("APP_LDFLAGS+=-Wl,-z,max-page-size=16384")
                        }
                    }
                }
            }
        } else if (project.plugins.hasPlugin("com.android.library")) {
            val androidExtension = project.extensions.getByName("android") as LibraryExtension
            androidExtension.apply {
                compileSdkVersion(36)
                buildToolsVersion("36.0.0")
                // The app already bundles these libraries with 16 KB alignment.
                val bundledLibrary = when (project.name) {
                    "isar_flutter_libs" -> "libisar.so"
                    "irondash_engine_context" -> "libirondash_engine_context_native.so"
                    else -> null
                }
                bundledLibrary?.let { library ->
                    packaging.jniLibs.excludes.add("**/$library")
                }
                if (namespace == null) {
                    namespace = project.group.toString()
                }
                defaultConfig {
                    externalNativeBuild {
                        cmake {
                            arguments.add("-DCMAKE_SHARED_LINKER_FLAGS=-Wl,-z,max-page-size=16384")
                        }
                        ndkBuild {
                            arguments.add("APP_LDFLAGS+=-Wl,-z,max-page-size=16384")
                        }
                    }
                }
            }
        }
    }
}

subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
