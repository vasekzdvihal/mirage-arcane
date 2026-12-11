# Scene authoring

How an agent builds game-night scenes for Mirage Arcane: the workflow, the tools, the user's rules, and the current state of the library. Read this before you create or change scenes. A new session should be able to continue the work from this page alone.

## How an agent helps

The user plans a session and describes each scene in words: place, mood, colors, music, sounds. The agent turns each description into a library scene:

1. **Lights:** create a Hue scene on the D&D zone with `create_hue_scene`. To animate it, add a palette (see [Animated lights](#animated-lights)).
2. **Music:** pick an existing playlist with the Spotify connector's `search`, or create one with `generate_playlist` and save it with `save_to_library`.
3. **Sound effect:** find a long YouTube ambience video with web search.
4. **Library scene:** link everything with `upsert_scene`: `hueSceneID`, `hueDynamic`, `music`, `effect`, `fadeSeconds`.
5. **Projector image:** the user usually adds it on the iPad. An agent can set one with `attach_image` from a file or URL.
6. **Check:** read the library back with `list_library`. Offer to play the Hue scene on the real lights with `preview_hue_scene`.

The user fires the scene from the iPad. An agent cannot start playback or show the image itself.

Ask before you delete anything. When a tool cannot do something, say so and give the workaround.

## Tools

### `mirage-arcane` MCP server (this repo)

`backend.md` describes every tool. These are the ones scene work uses:

| Step | Tools |
|---|---|
| Read the library | `list_library` |
| Structure | `create_campaign`, `create_location`. No tool renames or deletes them. |
| Scenes | `upsert_scene`, `delete_scene`, `attach_image` |
| Lights | `list_hue_home`, `list_hue_scenes`, `create_hue_scene`, `preview_hue_scene`, `delete_hue_scene` |
| Lights away from home | `design_lights`. The iPad creates the Hue scene later. |

Claude Code runs the server from the main checkout's `mcp/dist`. After `main` changes, pull and build in the main checkout (`pnpm --dir mcp build`), then start a new session to load the new tools.

### Spotify connector (claude.ai)

| Tool | Use |
|---|---|
| `search` | Find playlists in the user's library and in Spotify. Returns URIs. |
| `generate_playlist` | Create a new playlist from a description. Spotify picks the name. |
| `save_to_library` | Save a generated playlist, so it appears in the user's library. |

The connector cannot list a playlist's tracks, see or change folders, delete playlists, or control playback.

### Other tools

- **Web search** finds YouTube ambience videos for sound effects.
- **A one-off Node script** adds palettes to Hue scenes, because no MCP tool does that yet. See [Animated lights](#animated-lights).
- **The `DH Encounters` connector** (claude.ai) builds Daggerheart encounters. It is not used for scenes so far.

## The user's rules

### Lights

- Put every scene's lights on the Hue zone **D&D**. Find its id with `list_hue_home`. It holds Big White Lamp, Yellow Lamp, Chandelier and Kitchen LED. Do not use the Home zone or single rooms.
- The **Big White Lamp** points at the table so players can read their sheets. Keep it a warm, readable white in every scene. Tint it only slightly to match the mood, and keep it at 40% or more. Use the other three lamps for color and mood.
- Name Hue scenes `DnD <scene name>`, so they are easy to tell apart from the user's own scenes. Never delete a Hue scene you did not create.

### Music

- New playlists belong in the Spotify folder **By Claude**. The connector cannot use folders, so tell the user which playlists to move there. The user may delete the old playlists in that folder.
- The user's D&D folder holds mood playlists (Slow, Action, Fight, Epic, Playfull, Consequences, Creepy, Tavern, Menu, Travel & Exploration) and themed ones (DND Pirate Combat, DND Ocean Travel, Dnd Asian vibes).
- The playlist **D&D - Ideas** holds songs the user finds interesting for games. Ask the user for its songs when you need them.
- The user's taste: Witcher music for combat, Romanian Romani music for the Vistani, Slavic and Nordic dark folk (Wardruna style) for Barovia.
- Set `shuffle: false` for a playlist that tells a story in order. The scene then starts at track 1.

### Sound effects

- One YouTube video per scene, playing under the music. Pick long ambience videos (several hours) with no music.
- `upsert_scene` checks each video with YouTube's oEmbed endpoint. It refuses private, missing and embed-blocked videos.
- Always pass a `volume` of 35–45. Without it the effect plays at 100 and drowns the music.
- You choose by title and description only. Tell the user to listen, and offer a backup video.

## Scene fields

- `music` is `{type: "spotify", uri, name, shuffle, volume}` or `{type: "youtube", video, volume}`. `null` keeps the music that is already playing.
- `effect` is `{type: "youtube", video, volume}`. `video` takes a link or an 11-character id. `null` stops the previous effect.
- The wall image is set with `attach_image`.
- `fadeSeconds` is 0–10. Use 1 for a sudden scene such as combat, and 5–6 for a slow mood change.
- The iPad saves a whole scene when the user edits it. Ask the user not to edit the same scenes while you work, and read the library back with `list_library` at the end.

## Animated lights

- The app animates a scene by recalling the Hue scene's palette (`dynamic_palette`). The scene's `hueDynamic` flag turns this on.
- `create_hue_scene` saves fixed colors per light and **no palette**. With `hueDynamic` on, such a scene does not move.
- To animate a scene, add a `palette` and a `speed` (0 to 1) to the Hue scene with `PUT /clip/v2/resource/scene/<id>`:
  - Palette shape: `{ color: [{ color: { xy }, dimming: { brightness } }], dimming: [], color_temperature: [], effects: [] }`.
  - Reuse `loadConfig`, `rawRequest` and `hexToXy` from `mcp/dist/hue.js`. They read the paired bridge from `~/.config/mirage-arcane/hue.json`.
  - Test with `PUT { recall: { action: "dynamic_palette" } }`.
  - Then set `hueDynamic: true` with `upsert_scene`.
- Speed 0.25 is a slow glow. Speed 0.7 is fire.
- The palette moves on every light in the scene, the Big White Lamp included. Animate only scenes where reading at the table does not matter, or keep the palette warm.

## Library state (2026-12-10)

Campaign "My Campaign", Curse of Strahd, played in Czech. All lights are on the D&D zone.

| Location | Scene | Lights | Music | Sound effect |
|---|---|---|---|---|
| Common | Menu | Yellow and amber, **animated**, slow | Menu | — |
| Common | Zero Session | Bright warm, table lamp 100% | Cozy Fantasy RPG Creation | — |
| Common | Session Intro | Purple and sickly green, 6 s fade | Gothic Vampire Horror Narration | Rain and thunderstorm |
| Common | Battle | Red, 1 s fade | Witcher TTRPG Combat Anthems | — |
| Common | Horror Within | Very dark red, green and blue, pale table lamp | Tense Horror RPG Soundtrack (Saw style) | — |
| Nature | Vistani Camp | Fire colors, **animated**, fast | Campfire Folk Romani Soul | Campfire |
| Nature | Normal Woods | Dim autumn evening | Peaceful Autumn Forest Fantasy Walk | Autumn forest with birds |
| Nature | Barovia Forest | Fog grey and dark green, like Normal Woods but darker | Barovian Foggy Cursed Forest | Thunderstorm with owls and wolves |
| Town | Barovia Village | Cold grey | Slavic / Dark Folk / Pagan (Weljar) | Medieval village rain |
| Town | Barovia Inn | Dim yellow | Gloomy Gothic Inn Folk | Tavern chatter and fireplace |

Session Intro is for the narrated openings the user reads aloud: the hero tales, the rumors of Barovia, Madam Eva's dream, and Strahd above the village.

### Open items

- Projector images are missing on Vistani Camp, Barovia Village, Barovia Inn, Battle and Horror Within.
- The user still has to move the new playlists into "By Claude".
- Two sound effects need a listen. Barovia Village may have no murmuring voices. Normal Woods may sound like morning, not evening.
- Ideas the user has not decided on: an animated red Battle, a sound effect for Horror Within.
- Tool gaps: `create_hue_scene` has no palette option, and the MCP cannot rename or delete campaigns and locations.
