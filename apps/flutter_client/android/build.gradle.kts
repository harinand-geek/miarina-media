allprojects {
    repositories {
        google()
        mavenCentral()
        // Kotlin half of rustls-platform-verifier (TLS with the Android trust
        // store), published by the rustls project. Restricted to that group.
        maven {
            url = uri("https://github.com/rustls/rustls-platform-verifier/raw/maven-archive/android-release-support/maven/")
            content { includeGroup("org.rustls") }
        }
        // NewPipeExtractor (decision 0013: online listening on Android) and
        // its nanojson, built by JitPack from TeamNewPipe's tags. Restricted
        // to that group.
        maven {
            url = uri("https://jitpack.io")
            content { includeGroup("com.github.TeamNewPipe") }
        }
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
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
