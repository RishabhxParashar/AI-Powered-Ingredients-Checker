# Optional ML Kit script packs not bundled (PureCheck uses Latin OCR only).
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**

# Keep ALL ML Kit & Firebase Component registrars loaded by reflection at launch
# (prevents MlKitInitProvider from crashing with NoSuchMethodException on <init>()).
-keep class com.google.mlkit.** { *; }
-keep class com.google.firebase.components.** { *; }
-keep class com.google.android.datatransport.** { *; }
-keep class com.google.android.odml.** { *; }

# Keep LiteRT / TensorFlow Lite & JNI native bindings intact under R8.
-keep class org.tensorflow.lite.** { *; }
-keep class com.google.ai.edge.** { *; }
-keep class com.github.dart_lang.jni.** { *; }

# Keep Flutter plugins & SQLite reflective classes safe.
-keep class io.flutter.plugins.** { *; }
-keep class com.tekartik.sqflite.** { *; }
-keep class dev.fluttercommunity.plus.share.** { *; }
