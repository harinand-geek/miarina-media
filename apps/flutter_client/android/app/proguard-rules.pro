# Same rules as the Tauri Android app (docs/android-extractor-validation.md).
# rustls-platform-verifier: called from Rust through JNI.
-keep, includedescriptorclasses class org.rustls.platformverifier.** { *; }
# youtubedl-android unpacks Python/FFmpeg with Commons Compress, whose ZIP
# extra-field classes are created by reflection.
-keep class * implements org.apache.commons.compress.archivers.zip.ZipExtraField { *; }
# NewPipeExtractor (decision 0013): its JavaScript engine (Rhino) and the
# parsers it finds by name, as in the NewPipe app.
-keep class org.mozilla.javascript.** { *; }
-keep class org.mozilla.classfile.ClassFileWriter
-keep class org.schabi.newpipe.extractor.timeago.patterns.** { *; }
-keep class org.schabi.newpipe.extractor.services.youtube.protos.** { *; }
-dontwarn org.mozilla.javascript.**
-dontwarn javax.script.**
-dontwarn java.beans.**
-dontwarn jdk.dynalink.**
-dontwarn com.google.re2j.**
