# Architecture

The iPad app is the only required app on the devices. The scene library syncs through Firebase, see `backend.md`. Everything below works from the iPad's local copy, so firing a scene needs no database.

```
                   ┌── HTTPS, local network ──▶ Hue Bridge ──▶ lights
                   ├── HTTPS, internet ───────▶ Spotify Web API ──▶ Spotify on the Mac ──▶ speaker
iPad app ── tap ───┼── HTTP, local network ───▶ Mac player ──▶ YouTube in Chrome on the Mac ──▶ speaker
                   └── AirPlay mirroring ─────▶ Apple TV ──HDMI──▶ projector
```

## Firing a scene

A scene has slots. Each slot is a type plus its settings, so new types can be added later. `AppModel.fire(preset)` starts one independent task per slot. Each tile shows one status icon per slot: yellow while working, green on success, red on failure. The Log screen shows every step with timing.

| Slot | Types | Empty means |
|---|---|---|
| Lights: `hueSceneID`, `hueDynamic` | Hue scene | Lights stay as they are |
| `music` | Spotify playlist or album, or YouTube video | Music keeps playing |
| `effect` | YouTube video, played over the music | The previous effect stops |
| `wall` | Image | The projector keeps its picture |

`fadeSeconds` sets the Hue transition and the image crossfade. YouTube music pauses Spotify, and Spotify music stops YouTube music. Those side steps never fail the slot.

Scenes are cached in `Documents/presets-v2.json`. Images are JPEGs, at most 4K, stored in `Documents/images/` and named by SHA-256.

## Hue (`iPad/HueClient.swift`)

- CLIP API v2 on the bridge, over HTTPS.
- Discovery uses Bonjour `_hue._tcp`. The host name comes from the TXT record `bridgeid`: drop the middle `fffe` and add `.local`.
- Pairing: `POST /api` after the bridge button is pressed. The key is stored in the Keychain.
- Firing: `PUT /clip/v2/resource/scene/{id}` with `recall.action` set to `active`, or `dynamic_palette` for animated scenes.
- Scenes come from the official Hue app or from the MCP server. The app selects them, and creates one from a saved `lightDesign` when the bridge is in reach.

## Spotify (`iPad/SpotifyClient.swift`)

- Web API in Development Mode, with OAuth PKCE. The app holds no client secret.
- Redirect URI: `mirage-arcane://spotify-callback`. The refresh token is stored in the Keychain.
- Output is any visible Spotify Connect player, chosen in Setup. The default is the Mac desktop app.
- The player id is saved with its name. If the id changes, the app matches on the name.
- Firing order: list devices, transfer if not active, volume, play, wait 400 ms, shuffle, next.
- With shuffle off, play starts at track 1 and skips "next". Without the offset, a shuffle left on by the previous scene picks a random first track.
- **Stop sound** in the toolbar pauses Spotify and stops both Mac player slots. Lights and the wall stay.

## Mac player for YouTube (`mac-player/`, `iPad/MacPlayerClient.swift`)

YouTube plays in Chrome on the Mac, where the user is signed in to YouTube Premium, so there are no ads. An app web view on the iPad cannot sign in to Google, so it would always show ads.

- `pnpm --dir mac-player start` serves the API on port 7420, announces it with Bonjour `_mirage-player._tcp` (TXT `host`, `port`), and opens a Chrome window with the player page.
- The player page has two YouTube embedded players, Music and Effect. It takes commands over a server-sent event stream and reports state back. Videos loop until the next scene.
- The iPad calls `PUT /api/slots/{music|effect}` with `videoId` and `volume`, and `DELETE` to stop. A play answers only when the page reports playback, or with a clear error.
- The API needs the key from `~/.config/mirage-arcane/player.json`, entered in the iPad Setup. Only this Mac can open the page, and the page refuses other browser origins.
- Chrome allows sound only after a click on the page. Click **Start** once per session.
- YouTube's embedded-player rules apply: each player stays visible and at least 200 × 200 px, with nothing drawn over it. Keep the player window visible on the Mac. A muted video also pauses while its window is hidden.

## Projector (`iPad/ExternalDisplay.swift`)

- The user starts Screen Mirroring to the Apple TV. An app cannot start it.
- The app then receives an external scene and shows `ExternalStageView`, which replaces the mirrored picture.
- Crossfade: a new image layer fades in over the old one, and the old layer is removed afterwards.
- The app must stay open on the iPad. It disables the idle timer so the iPad does not lock.

## Apple TV fallback (`TV/`, `Shared/Link.swift`)

Used only when no second screen is connected. The TV app advertises `_mirage-arcane._tcp`, and the iPad connects over TCP with length-prefixed frames.

1. The iPad sends `show(hash)`.
2. If the TV has the file, it displays it and replies `shown`.
3. If not, it replies `need`, the iPad sends `put` with the bytes, and the TV stores, displays and replies `shown`.

This also recovers when tvOS purges its cache.

## Test hooks

`AppModel.init` reads launch arguments so an agent can drive the app without touching the screen. Results go to `Documents/spike-status.txt`.

| Argument | Effect |
|---|---|
| `-pairHue` | Finds the bridge, retries pairing for 5 minutes |
| `-fireHueScene <id>` | Fires one Hue scene |
| `-spotifyClient <id>` | Saves the Spotify Client ID |
| `-loginSpotify` | Opens login, then lists players and playlists |
| `-playSpotify <uri> <device>` | Plays a playlist on a named player |
| `-fireFirstPreset` | Fires the first preset after 4 seconds |
| `-macPlayerKey <key>` | Saves the Mac player key |
| `-firePreset <name>` | Waits for the scene and the Mac player, fires the scene, and writes each slot's result |

On a real device, pass arguments after `--`:

```bash
xcrun devicectl device process launch --device <udid> --terminate-existing \
  cz.zdvihal.miragearcane.ipad -- -pairHue
```
