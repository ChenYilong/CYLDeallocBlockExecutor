// Shared by :core and :binding: what Maven Central requires (POM metadata, sources, javadoc, signatures) and a local staging
// repository whose content scripts/publish-platforms.sh zips and uploads to the Central Portal.
// JitPack and `publishToMavenLocal` are not changed by it: signing happens only when a key is given.
//   -PmavenGroup=io.github.chenyilong   the verified Central namespace (the default stays com.github.ChenYilong, which JitPack uses)
//   ORG_GRADLE_PROJECT_signingInMemoryKey / ORG_GRADLE_PROJECT_signingInMemoryKeyPassword   the armored PGP key and its passphrase
apply(plugin = "signing")

val signingKey = (findProperty("signingInMemoryKey") as String?)?.takeIf { it.isNotBlank() }

extensions.configure<PublishingExtension> {
    repositories {
        maven {
            name = "staging"
            url = uri(rootProject.layout.buildDirectory.dir("central-staging"))
        }
    }
    publications.withType<MavenPublication>().configureEach {
        pom {
            name.set("CYLDeallocBlockExecutor (${this@configureEach.artifactId})")
            description.set("Lifecycle and teardown blocks for any object, aligned with the iOS CYLDeallocBlockExecutor API.")
            url.set("https://github.com/ChenYilong/CYLDeallocBlockExecutor")
            licenses {
                license {
                    name.set("MIT License")
                    url.set("https://github.com/ChenYilong/CYLDeallocBlockExecutor/blob/master/LICENSE")
                }
            }
            developers {
                developer {
                    name.set("ChenYilong")
                    url.set("https://github.com/ChenYilong")
                }
            }
            scm {
                url.set("https://github.com/ChenYilong/CYLDeallocBlockExecutor")
                connection.set("scm:git:https://github.com/ChenYilong/CYLDeallocBlockExecutor.git")
                developerConnection.set("scm:git:https://github.com/ChenYilong/CYLDeallocBlockExecutor.git")
            }
        }
    }
}

if (signingKey != null) {
    extensions.configure<SigningExtension> {
        useInMemoryPgpKeys(signingKey, findProperty("signingInMemoryKeyPassword") as String?)
        sign(extensions.getByType<PublishingExtension>().publications)
    }
}
