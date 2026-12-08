group = "com.minhtritc97.kyc_flutter"
version = "1.0"

// No Kotlin: the plugin is plain Java so it does not have to apply the Kotlin
// Gradle plugin, which works the same under AGP 8 and AGP 9.
plugins {
    id("com.android.library")
}

android {
    namespace = "com.minhtritc97.kyc_flutter"

    compileSdk = 36

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        minSdk = 21
    }
}
