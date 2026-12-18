# Android build notes

Godot Android exports require ETC2/ASTC texture import to be enabled for the Android export target. This project sets:

`rendering/textures/vram_compression/import_etc2_astc=true`

The export preset leaves Gradle Min SDK and Target SDK overrides blank because the project uses the official prebuilt Android export templates rather than a custom Gradle build.

The CI image supplies Godot 4.4, Android export templates, OpenJDK 17, Android SDK, and a debug keystore. The current workflow runs a debug APK export and uploads the APK as a short-lived Actions artifact.
