# Roadmap

## Done: proof of concept (2026-11-08)

Working on the real iPad (8th generation, iPadOS 26.7): one tap changes the Hue scene, starts a Spotify playlist on the Mac, and shows an image on the projector through AirPlay.

## Not tested yet

- Spotify after a long idle period, such as 30 minutes with the Mac player paused.
- AirPlay stability over a full session.
- The iPad turning a saved light design into a real Hue scene.

## Done: cloud library and agent tools

Google login, Firebase sync, and an MCP server that builds the library and designs Hue scenes. See `backend.md`.

## Done: first real scenes (2026-11-09)

An agent replaced the test content with scenes through the MCP server, with lights, playlists and images.

## Done: YouTube music and effects (2026-11-15)

Scenes have slots. Music can come from Spotify or YouTube, and an effect sound such as a thunderstorm can play over it. YouTube plays through the Mac player in Chrome, signed in to YouTube Premium.

Tested on 2026-11-15: a scene fired from the iPad played YouTube sound on the Mac after the Start click. Not tested yet: Premium without ads in the embedded player, and music and effect playing at once.

First game night (Curse of Strahd, session zero) on 2026-12-10. Added from it: **Stop sound**, and playlists that start at track 1 when shuffle is off.

## Next

1. **Mixer page.** A second full page behind a floating button at bottom right, with big vertical faders for the sounds that play now. Fader changes are live only, with a mark at the scene's level. Then live Hue controls: brightness, flash, full light, blackout. The design was approved as a mockup; the Hue part is still open.
2. **YouTube video on the wall.** A `youtube` type for the `wall` slot. The video must play on the iPad's second screen, where nobody is signed in, so it would show ads. The Mac cannot reach the projector. The design is open.
3. **Spotify access for agents.** Best candidate is `marcelmarais/spotify-mcp-server`. It needs Node 26.8.1 or newer, the Spotify Client Secret, and one more redirect URI. Until then, playlist URIs come from the app.
4. **Playlists in Spotify folders** may be missing from the playlist picker. Not confirmed yet; log the paged replies from `/me/playlists` to check.
5. **Pre-session check screen** for all systems, including the Mac player's Start click.
6. **Mac player as a login item**, so it starts with the Mac.
7. **Remove the old flat scene fields** from Firestore, after the user agrees.

## Later

- Volume fades, one-shot sound effects.
- Pin the Hue root CA and check the bridge ID against the certificate. Remove the test hooks or put them behind a debug flag.
- If the Apple TV fallback is ever used for real, add pairing and encryption to its network link, and limit image and cache size. Today any device on the network can connect to it.
