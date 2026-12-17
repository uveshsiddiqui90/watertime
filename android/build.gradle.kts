plugins {
  // ...

  // Add the dependency for the Google services Gradle plugin
  id("com.google.gms.google-services") version "4.4.4" apply false

}

allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory = rootProject.layout.buildDirectory.dir("../../build").get()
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

// NOTE: Do not add a legacy `buildscript` classpath here.
// Plugin versions (AGP 8.7.3, Kotlin 2.1.0) are managed in settings.gradle.kts.
// Adding com.android.tools.build:gradle:8.2.0 here overrides AGP 8.7.3 and
// breaks compileSdk 36 / Firebase.