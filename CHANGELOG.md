# Changelog

## [Unreleased]

### Added

- One-tap scenes on a native iPad app: a Hue scene, a Spotify playlist, and a full-screen image on the projector through AirPlay.
- Per-system status on each scene tile, and a log with timing. One failing system never blocks the others.
- Google login and a cloud library of campaigns, locations, scenes and images in Firebase, with live sync and a local copy on the iPad.
- Automatic upload of existing local scenes on first login.
- MCP server that lets an agent build the library and attach images.
- Hue tools for agents: list rooms, lights and scenes, create scenes from colors, preview and delete them.
- Light designs saved while away from home, which the iPad creates on the bridge when it is back in reach.
- Fallback Apple TV app, and `scripts/install.sh` for the 7-day reinstall.
- Scene slots: lights, music, effect and wall. Each slot has a type, so new sources can be added without changing old scenes.
- YouTube as a music source, and YouTube effect sounds such as a thunderstorm over the music. They loop until the next scene.
- Mac player: plays YouTube in Chrome on the Mac, signed in to YouTube Premium, controlled from the iPad over the home network with a key.
- The MCP server sets music and effects, and checks each YouTube video with YouTube before saving it.
- **Stop sound** button on the scene screen. It pauses Spotify and stops YouTube music and effects. Lights and the wall image stay.
- First real scene library, built by an agent through the MCP server: Common (Menu), Nature (Fall Forest, Barovia Mists, Dark Forest), and Town (Inn, Barovia Village), each with a Hue scene, a playlist and an image.
- Scene-authoring rules for agents in `docs/scene-authoring.md`.

### Changed

- YouTube music pauses Spotify, and Spotify music stops YouTube music. A scene without an effect stops the previous effect.
- The scene editor has a source picker for music, and fields for YouTube links and volume.
- A playlist with shuffle off always starts at track 1.

### Fixed

- The Mac player no longer crashes when Chrome does not answer at start, and a crash no longer leaves an old Bonjour announcement behind.

### Removed

- The test scenes, groups and placeholder images from the proof of concept.

### Security

- Security rules give each user access only to their own data, covered by emulator tests.
- The MCP checks the bridge certificate against the Hue root CA and the paired bridge id.
- The Mac player needs a key for every command. Only the Mac itself can open the player page, and the page refuses other browser origins.
- Firebase config, tokens and bridge keys stay out of this public repo.
