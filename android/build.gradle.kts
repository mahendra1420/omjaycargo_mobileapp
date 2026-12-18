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
    // Keep plugins cached on a different Windows drive (e.g. C:) on their own root
    // so AGP unit-test config tasks do not fail calling Path.relativize across drives.
    if (project.projectDir.toPath().root == newSubprojectBuildDir.asFile.toPath().root) {
        project.layout.buildDirectory.value(newSubprojectBuildDir)
    }

    if (project.name != "app") {
        tasks.withType(org.jetbrains.kotlin.gradle.tasks.KotlinCompile::class.java)
            .configureEach {
                compilerOptions.jvmTarget.set(
                    project.provider {
                        val androidExt = project.extensions.findByName("android")
                            as? com.android.build.gradle.BaseExtension
                        val target =
                            androidExt?.compileOptions?.targetCompatibility?.toString() ?: "11"
                        org.jetbrains.kotlin.gradle.dsl.JvmTarget.fromTarget(target)
                    }
                )
            }
    }
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
