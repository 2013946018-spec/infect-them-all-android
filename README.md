# Infect Them All 2 Style Remake (Independent Fan-Made Edition)

**Android version:** 1.0.0  
**Engine:** Godot 4.4  
**Target:** Android ARMv7 / ARM64  
**Network:** Offline gameplay; no internet permission requested.

This is an independent, non-official top-down zombie strategy game inspired by the broad gameplay loop of *Infect Them All 2*. It is not the original game, not an official port, and does not contain proprietary original game files.

## Playable systems in this edition

- Eight selectable zombie archetypes with distinct movement/health profiles and special abilities.
- Infected survivors join and follow the player's horde.
- Horde AI automatically chases and attacks nearby hostile units.
- Hostile police, soldiers, elite shooters and a large robot boss unit.
- Boss encounters in campaign and tower progression.
- Campaign stages, tower floors, survival waves and a timed blitz mode.
- Persistent gold and upgrades for movement speed, health and infection range.
- Combo/reward popups, hit particles, health bars, cooldowns and stage summaries.
- Three rotating map themes: urban streets, park and industrial road.
- Landscape touch controls with a virtual movement stick and special-skill button.
- Progress stored locally on the device.

## Controls

- Left virtual stick: move.
- Red SKILL button: use the selected zombie's active ability.
- Pause icon in the upper right: pause or return to the main menu.
- The game can also be tested with WASD / arrow keys in the desktop editor.

## Asset credits and licenses

See [ASSET_CREDITS.md](ASSET_CREDITS.md). The bundled external sprites are CC0 assets. No assets are extracted from the commercial *Infect Them All* games.

## Android build

Every push to `main` runs the **Build Android APK** GitHub Actions workflow. When a run succeeds, download the artifact named `InfectThemAll-Android-debug`.

The APK is debug-signed for testing, not a Play Store production release. Android may display the usual unknown-source installation warning.

## Important scope notes

This is a feature-complete first independent remake release, not a one-to-one recreation of the commercial sequel. The campaign stages and three map themes are generated/parametric rather than the original hand-authored 100-stage campaign. Some character classes share the bundled animated zombie base model with different gameplay tuning and tinting. The original sequel's complete art, 3D models, audio, exact animations, enemy roster and level data are not included.

The game has passed the headless Godot project validation and Android APK export in CI. It still needs hands-on testing across target Android devices, including your vivo phone.

## License

The game code in this repository is MIT-licensed. Third-party art remains under the license stated in [ASSET_CREDITS.md](ASSET_CREDITS.md).
