# Dart JNI bindings look up these plugin methods using their original JVM descriptors.
-keep,includedescriptorclasses class io.flutter.plugins.sharedpreferences.** { *; }
-keep interface kotlin.coroutines.Continuation { *; }
# Dart JNI (shared_preferences_android) resolves Kotlin coroutine classes by name at runtime.
# R8 strips them in release builds -> ClassNotFoundException: kotlin/coroutines/intrinsics/CoroutineSingletons
-keep class kotlin.coroutines.** { *; }
-keep class kotlin.coroutines.intrinsics.CoroutineSingletons { *; }
-keep class kotlin.Result { *; }
-keep class kotlin.Unit { *; }
-keep class kotlinx.coroutines.** { *; }

# Dart JNI looks up many kotlin stdlib classes by name (kotlin.Result$Failure, kotlin.Result$Companion, ...). Keep the whole stdlib.
-keep class kotlin.** { *; }
-keep interface kotlin.** { *; }
-dontwarn kotlin.**
-dontwarn kotlinx.coroutines.**
