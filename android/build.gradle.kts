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
subprojects {
    project.evaluationDependsOn(":app")
}

subprojects {
    val applyCompileSdk: Project.() -> Unit = {
        val android = extensions.findByName("android")
        if (android != null) {
            for (m in android.javaClass.methods) {
                if (m.name in listOf("compileSdkVersion", "setCompileSdkVersion", "setCompileSdk") && m.parameterCount == 1) {
                    try {
                        val paramType = m.parameterTypes[0]
                        if (paramType == Int::class.javaPrimitiveType || paramType == java.lang.Integer::class.java) {
                            m.invoke(android, 36)
                            break
                        }
                    } catch (_: Throwable) {}
                }
            }
        }
    }

    if (state.executed) {
        applyCompileSdk()
    } else {
        afterEvaluate {
            applyCompileSdk()
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
