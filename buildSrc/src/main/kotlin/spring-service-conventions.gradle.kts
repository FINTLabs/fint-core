plugins {
    id("org.springframework.boot")
    id("io.spring.dependency-management")
    id("org.jetbrains.kotlin.jvm")
    id("org.jetbrains.kotlin.plugin.spring")
    id("org.jetbrains.kotlin.plugin.lombok")
    id("org.jlleitschuh.gradle.ktlint")
    java
}

dependencyLocking {
    lockAllConfigurations()
}

group = "no.fintlabs"
version = System.getenv("RELEASE_VERSION") ?: "0.0.1-SNAPSHOT"

java {
    toolchain {
        languageVersion = JavaLanguageVersion.of(25)
    }
}

// Dependabot resolves with JDK 21. This makes it use 25.
tasks.withType<JavaCompile>().configureEach {
    options.release.set(25)
}

configurations {
    compileOnly {
        extendsFrom(configurations.annotationProcessor.get())
    }
}

configurations.matching { it.name.startsWith("ktlint") }.configureEach {
    withDependencies {
        // ktlint uses its own Kotlin dependencies.
        // The application can compile and run with a newer Kotlin version.
        // Apply this rule after the Spring rules to use the versions specified by ktlint.
        resolutionStrategy.eachDependency {
            val requestedVersion = requested.version
            if (requested.group == "org.jetbrains.kotlin" && !requestedVersion.isNullOrBlank()) {
                useVersion(requestedVersion)
            }
        }
    }
}

dependencies {
    constraints {
        implementation("at.yawk.lz4:lz4-java:1.11.4") {
            because("Versions before 1.11.4 contain a known vulnerability")
        }
        implementation("org.xerial.snappy:snappy-java:1.1.10.9") {
            because("Versions before 1.1.10.9 contain a known vulnerability")
        }
    }

    implementation("org.springframework.boot:spring-boot-starter-web")
    implementation("org.springframework.boot:spring-boot-starter-actuator")
    implementation("org.springframework.boot:spring-boot-configuration-processor")
    implementation("org.springframework.boot:spring-boot-starter-data-mongodb")
    implementation("org.springframework.boot:spring-boot-starter-kafka")

    implementation("org.jetbrains.kotlin:kotlin-stdlib-jdk8")
    implementation("tools.jackson.module:jackson-module-kotlin")
    implementation("com.github.ben-manes.caffeine:caffeine:3.2.3")
    implementation("no.fintlabs:fint-core-infra-models:3.4.3")

    compileOnly("org.projectlombok:lombok")
    annotationProcessor("org.projectlombok:lombok")

    runtimeOnly("io.micrometer:micrometer-registry-prometheus")

    implementation("no.novari:fint-core-information-model:0.8.2")
}

testing {
    suites {
        withType<JvmTestSuite>().configureEach {
            useJUnitJupiter()
            dependencies {
                implementation("io.mockk:mockk:1.13.13")
                implementation("org.springframework.boot:spring-boot-starter-test")
                implementation("org.jetbrains.kotlin:kotlin-test")
                implementation("org.springframework.boot:spring-boot-starter-kafka-test")
                implementation("org.testcontainers:testcontainers-junit-jupiter")
            }
        }
    }
}

ktlint {
    version.set("1.8.0")
}

tasks.named("check") {
    dependsOn("ktlintCheck")
}
