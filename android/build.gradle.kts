plugins {
    id("com.android.application") version "9.5.3"
}

// 辞書とモデルが 1 つの ABI あたり 160 MB あるので、APK は ABI ごとに作る
val abi = providers.gradleProperty("abi").getOrElse("arm64-v8a")

android {
    namespace = "io.github.aster_void.minomo"
    compileSdk = 36
    buildToolsVersion = "36.0.0"
    ndkVersion = "29.0.14206865"

    defaultConfig {
        applicationId = "io.github.aster_void.minomo"
        minSdk = 30
        targetSdk = 36
        versionCode = 1
        versionName = "0.1.0"
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
        ndk { abiFilters += abi }
        externalNativeBuild {
            cmake {
                targets += "minomo"
                arguments += listOf(
                    "-DANDROID_STL=c++_static",
                    "-DMINOMO_LLAMA=${System.getenv("MINOMO_LLAMA")}",
                    "-DMINOMO_MODEL=${System.getenv("MINOMO_MODEL")}",
                    "-DMINOMO_DICTIONARY=${file("build/minomo/dictionary")}",
                )
            }
        }
    }
    externalNativeBuild {
        cmake {
            path = file("src/main/cpp/CMakeLists.txt")
            version = "3.31.6"
        }
    }
    buildTypes {
        release { signingConfig = signingConfigs.getByName("debug") }
    }
    testBuildType = "release"
    sourceSets.getByName("main").assets.srcDir("build/minomo/assets")
}

dependencies {
    androidTestImplementation("androidx.test:runner:1.7.0")
    androidTestImplementation("androidx.test.uiautomator:uiautomator:2.3.0")
    androidTestImplementation("junit:junit:4.13.2")
}
