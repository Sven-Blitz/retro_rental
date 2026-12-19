"""Install the pinned Media3 dependencies in the generated Godot Gradle app."""
import pathlib
import sys

path = pathlib.Path(sys.argv[1])
text = path.read_text(encoding="utf-8")
marker = "// Retro Rental Media3 dependencies"
if marker not in text:
    # An additional top-level dependencies block is valid in Groovy Gradle.
    path.write_text(text.rstrip() + """
// Retro Rental Media3 dependencies
dependencies {
    implementation 'androidx.media3:media3-exoplayer:1.6.1'
    implementation 'androidx.media3:media3-ui:1.6.1'
    implementation 'androidx.media3:media3-datasource-okhttp:1.6.1'
    implementation 'androidx.media3:media3-exoplayer-hls:1.6.1'
}
""", encoding="utf-8")
