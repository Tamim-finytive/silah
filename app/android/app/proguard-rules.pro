# Preserve generic signatures & annotations for Gson serialization (flutter_local_notifications)
-keepattributes Signature
-keepattributes *Annotation*

# Preserve Gson & TypeToken classes used by flutter_local_notifications scheduled alarms
-keep class com.google.gson.** { *; }
-keep class * extends com.google.gson.reflect.TypeToken
-keep class * extends com.google.gson.TypeAdapter

# Preserve flutter_local_notifications classes and scheduled alarm receivers in release builds
-keep class com.dexterous.flutterlocalnotifications.** { *; }
-dontwarn com.dexterous.flutterlocalnotifications.**

# Preserve R.raw and notification icon resources (e.g., azan1, ic_stat_silah)
-keepclassmembers class **.R$raw {
    public static <fields>;
}
-keep class **.R$raw { *; }
-keepclassmembers class **.R$drawable {
    public static <fields>;
}

# Preserve mobile_scanner, CameraX, and MLKit Barcode classes in release builds
-keep class dev.steenbakker.mobile_scanner.** { *; }
-keep class com.google.mlkit.** { *; }
-keep class androidx.camera.** { *; }
-dontwarn com.google.mlkit.**
-dontwarn androidx.camera.**

# Preserve Google Play Services SMS User Consent API
-keep class com.google.android.gms.auth.api.phone.** { *; }
-dontwarn com.google.android.gms.auth.api.phone.**
