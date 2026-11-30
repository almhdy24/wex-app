# R8 rules for release builds. Flutter's own rules (flutter_proguard_rules.pro) and the plugins'
# consumer rules are applied automatically; this file only adds what the pubspec plugins need
# and do not ship themselves. Derived from pubspec.yaml:
#   firebase_core / firebase_messaging / google_sign_in  -> Google Play services + Firebase AARs
#       carry their own consumer rules; only Play Core stubs are silenced below.
#   flutter_local_notifications -> Gson reflection over its model classes (plugin README: add the
#       Gson rules + keep the models).
#   flutter_secure_storage -> androidx.security / Tink pull compile-only annotation classes.
#   shared_preferences, url_launcher, image_picker, flutter_image_compress, cached_network_image,
#       path_provider -> no extra rules.

# ---- flutter_local_notifications (Gson) ----
-keepattributes Signature
-keepattributes *Annotation*
-keep class com.dexterous.flutterlocalnotifications.models.** { *; }
-keep class * extends com.google.gson.TypeAdapter
-keep class * implements com.google.gson.TypeAdapterFactory
-keep class * implements com.google.gson.JsonSerializer
-keep class * implements com.google.gson.JsonDeserializer
-keepclassmembers,allowobfuscation class * {
    @com.google.gson.annotations.SerializedName <fields>;
}
-keep,allowobfuscation,allowshrinking class com.google.gson.reflect.TypeToken
-keep,allowobfuscation,allowshrinking class * extends com.google.gson.reflect.TypeToken
-dontwarn sun.misc.**

# ---- flutter_secure_storage ----
-keep class com.it_nomads.fluttersecurestorage.** { *; }
-dontwarn com.google.errorprone.annotations.**
-dontwarn javax.annotation.**
-dontwarn org.checkerframework.**

# ---- Play Core references in the Flutter embedding (deferred components are not used) ----
-dontwarn com.google.android.play.core.**
