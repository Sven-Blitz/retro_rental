# Godot's native engine calls Java by name through JNI. Initially preserve
# the bridge and generated activity broadly; narrow only after device tests.
-keep class org.godotengine.** { *; }
-keep class com.godot.game.** { *; }

# Godot v2 discovers this plugin via its manifest string and invokes the
# @UsedByGodot methods by reflection. Preserve the constructor, names and API.
-keep class com.svenblitz.retrorental.RetroRentalVault { *; }
-keepattributes RuntimeVisibleAnnotations,RuntimeInvisibleAnnotations,AnnotationDefault

# Other application helpers, AndroidX, Media3 and OkHttp are eligible for R8.
# Their libraries' consumer rules are merged automatically. Do not suppress
# all missing-class warnings or disable optimization/obfuscation globally.
