# Infect Them All Remake - Android prototype

An independent, offline, top-down zombie infection prototype. It is not the original game or an official port and contains no original proprietary assets.

## Current gameplay
- Landscape top-down arena.
- Green zombie player and virtual joystick.
- Survivors flee from nearby zombies.
- Close-range automatic infection.
- Infected people join the horde and follow the player.
- Clear each area to unlock a procedurally populated next level.
- No network access is requested.

## Android build
Every push to `main` runs the **Build Android APK** GitHub Actions workflow.
Open the repository's **Actions** tab. When the run succeeds, download the artifact named `InfectThemAll-Android-debug`. It contains a debug-signed APK for testing on Android.

## Limitations
This is an early prototype with original procedural placeholder graphics. It does not yet reproduce the original game's art, animation, authored campaign, full roster, bosses, progression, audio, or menus. Those require additional development and original/licensed assets.

## Build environment
Godot 4.4 CI image with Android export templates and Android SDK.
