# ==============================================================================
# FaceLinkAI - ProGuard / R8 Rules for Release Builds
# ==============================================================================

# Microsoft ONNX Runtime Java & Native JNI interface
# Preserves all classes, methods, fields, and JNI bindings required by libonnxruntime4j_jni.so
-keep class ai.onnxruntime.** { *; }
-dontwarn ai.onnxruntime.**

# Flutter ONNX Runtime Plugin
# Preserves Kotlin method channel handlers and type mappings
-keep class com.masicai.flutteronnxruntime.** { *; }
-dontwarn com.masicai.flutteronnxruntime.**
