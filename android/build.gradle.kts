allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
// Every Android module, plugin modules included, must compile against API 36:
// the CI runner installs only that platform, and some plugins still declare 34
// or 35. This must run before `evaluationDependsOn(":app")` below, which
// evaluates the modules early.
subprojects {
    apply(from = rootProject.file("force-compile-sdk-36.gradle"))
}

subprojects {
    project.evaluationDependsOn(":app")
}

// Android lint's release ("lintVital") pass crashes inside the Firebase
// plugin with the AGP/lint toolchain used for release builds
// (NoSuchMethodError: java.util.List.removeLast). Code quality is gated by
// `flutter analyze` in CI instead, so skip that pass for every module.
subprojects {
    tasks.matching { it.name.startsWith("lintVital") }.configureEach {
        enabled = false
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
